package com.nyayasetu.service;

import com.nyayasetu.dto.WalletResponse;
import com.nyayasetu.dto.WalletTransactionResponse;
import com.nyayasetu.dto.WithdrawalResponse;
import com.nyayasetu.model.AdvocateBooking;
import com.nyayasetu.model.Lawyer;
import com.nyayasetu.model.WalletWithdrawal;
import com.nyayasetu.repository.BookingRepository;
import com.nyayasetu.repository.ClientProfileRepository;
import com.nyayasetu.repository.LawyerRepository;
import com.nyayasetu.repository.WalletWithdrawalRepository;
import org.springframework.stereotype.Service;

import java.math.BigDecimal;
import java.math.RoundingMode;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.List;
import java.util.concurrent.ExecutionException;

/**
 * Advocate earnings, derived from completed consultations only.
 *
 * A figure is never invented: earnings are billable minutes multiplied by the
 * advocate's own advertised rate for the consultation mode, and withdrawals are
 * requests recorded for manual review rather than payouts.
 */
@Service
public class WalletService {

    private static final String STATUS_REQUESTED = "REQUESTED";
    private static final String STATUS_APPROVED = "APPROVED";
    private static final String STATUS_PAID = "PAID";
    private static final int MAX_NOTE_LENGTH = 500;

    private final BookingRepository bookingRepository;
    private final LawyerRepository lawyerRepository;
    private final WalletWithdrawalRepository withdrawalRepository;
    private final ClientProfileRepository clientProfileRepository;
    private final AuditService auditService;

    public WalletService(BookingRepository bookingRepository,
                         LawyerRepository lawyerRepository,
                         WalletWithdrawalRepository withdrawalRepository,
                         ClientProfileRepository clientProfileRepository,
                         AuditService auditService) {
        this.bookingRepository = bookingRepository;
        this.lawyerRepository = lawyerRepository;
        this.withdrawalRepository = withdrawalRepository;
        this.clientProfileRepository = clientProfileRepository;
        this.auditService = auditService;
    }

    public WalletResponse getWallet(String email) throws ExecutionException, InterruptedException {
        return buildWallet(requireActiveLawyer(email));
    }

    public List<WithdrawalResponse> getWithdrawals(String email) throws ExecutionException, InterruptedException {
        Lawyer lawyer = requireActiveLawyer(email);
        List<WithdrawalResponse> responses = new ArrayList<>();
        for (WalletWithdrawal withdrawal : withdrawalRepository.findByLawyerId(lawyer.getId())) {
            responses.add(new WithdrawalResponse(withdrawal));
        }
        return responses;
    }

    /**
     * Records a request for manual review. No payout is initiated here, so the
     * stored status is always REQUESTED and the amount must fit the balance.
     */
    public WithdrawalResponse requestWithdrawal(String email, String userId, Double amount, String note)
            throws ExecutionException, InterruptedException {
        Lawyer lawyer = requireActiveLawyer(email);
        if (amount == null || amount.isNaN() || amount.isInfinite() || amount <= 0) {
            throw new IllegalArgumentException("Enter a withdrawal amount greater than zero");
        }
        double requested = round2(amount);
        if (requested <= 0) {
            throw new IllegalArgumentException("Enter a withdrawal amount greater than zero");
        }

        WalletResponse wallet = buildWallet(lawyer);
        double available = wallet.getAvailableBalance() != null ? wallet.getAvailableBalance() : 0.0;
        if (requested > available + 0.004) {
            throw new IllegalStateException("The requested amount is more than your available balance of INR "
                    + formatAmount(available));
        }

        String cleanNote = note == null ? "" : note.trim();
        if (cleanNote.length() > MAX_NOTE_LENGTH) {
            cleanNote = cleanNote.substring(0, MAX_NOTE_LENGTH);
        }

        long now = System.currentTimeMillis();
        WalletWithdrawal withdrawal = new WalletWithdrawal();
        withdrawal.setLawyerId(lawyer.getId());
        withdrawal.setAdvocateUserId(userId);
        withdrawal.setAdvocateEmail(email != null ? email : "");
        withdrawal.setAmount(requested);
        withdrawal.setNote(cleanNote);
        withdrawal.setStatus(STATUS_REQUESTED);
        withdrawal.setRequestedAt(now);
        withdrawal.setUpdatedAt(now);

        WalletWithdrawal saved = withdrawalRepository.save(withdrawal);
        auditService.logEvent(userId, email, "withdrawal_requested", "walletWithdrawal",
                saved.getId(), "Withdrawal request of INR " + formatAmount(requested));

        return new WithdrawalResponse(saved);
    }

    private WalletResponse buildWallet(Lawyer lawyer) throws ExecutionException, InterruptedException {
        List<AdvocateBooking> bookings = bookingRepository.findByLawyerId(lawyer.getId());
        List<WalletTransactionResponse> transactions = new ArrayList<>();
        double totalEarned = 0.0;
        int totalMinutes = 0;
        int completedConsultations = 0;

        for (AdvocateBooking booking : bookings) {
            if (!"completed".equals(booking.getStatus())) {
                continue;
            }
            completedConsultations++;
            int minutes = ConsultationPricing.durationMinutes(booking);
            double rate = ConsultationPricing.earningRatePerMinute(booking, lawyer);
            double amount = ConsultationPricing.round2(minutes * rate);
            totalEarned += amount;
            totalMinutes += minutes;
            transactions.add(new WalletTransactionResponse(
                    booking.getId(),
                    referenceFor(booking.getId()),
                    transactionDate(booking),
                    clientNameFor(booking),
                    booking.getMode(),
                    booking.getPracticeArea(),
                    minutes,
                    rate,
                    amount,
                    booking.getStatus()));
        }

        transactions.sort(Comparator.comparing(
                (WalletTransactionResponse t) -> t.getDate() != null ? t.getDate() : 0L).reversed());

        double pending = 0.0;
        double paidOut = 0.0;
        for (WalletWithdrawal withdrawal : withdrawalRepository.findByLawyerId(lawyer.getId())) {
            double value = withdrawal.getAmount() != null ? withdrawal.getAmount() : 0.0;
            if (STATUS_REQUESTED.equals(withdrawal.getStatus()) || STATUS_APPROVED.equals(withdrawal.getStatus())) {
                pending += value;
            } else if (STATUS_PAID.equals(withdrawal.getStatus())) {
                paidOut += value;
            }
        }

        return new WalletResponse(
                lawyer.getId(),
                lawyer.getName(),
                "INR",
                round2(totalEarned),
                round2(pending),
                round2(totalEarned - pending - paidOut),
                round2(paidOut),
                completedConsultations,
                totalMinutes,
                transactions);
    }

    /**
     * The authenticated user is keyed by Firebase email while bookings and rates
     * are keyed by the lawyer document, so the email is the join. An active
     * application wins over an older rejected one for the same address.
     */
    private Lawyer requireActiveLawyer(String email) throws ExecutionException, InterruptedException {
        if (email == null || email.isBlank()) {
            throw new SecurityException("Not an active lawyer");
        }
        Lawyer pending = null;
        for (Lawyer candidate : lawyerRepository.findAll()) {
            String candidateEmail = candidate.getEmail();
            if (candidateEmail == null || !candidateEmail.trim().equalsIgnoreCase(email.trim())) {
                continue;
            }
            if ("active".equals(candidate.getStatus())) {
                return candidate;
            }
            if (pending == null) {
                pending = candidate;
            }
        }
        if (pending != null) {
            throw new SecurityException("Not an active lawyer");
        }
        throw new SecurityException("No advocate profile is linked to this account");
    }

    // Minutes and rate come from ConsultationPricing, so the advocate wallet
    // cannot price a consultation differently from the client's own charge
    // (review item 1070).

    private Long transactionDate(AdvocateBooking booking) {
        Long completedAt = booking.getCompletedAt();
        if (completedAt != null && completedAt > 0) {
            return completedAt;
        }
        return booking.getScheduledStartsAt() != null ? booking.getScheduledStartsAt() : 0L;
    }

    private String clientNameFor(AdvocateBooking booking) throws ExecutionException, InterruptedException {
        String alias = booking.getClientAlias();
        if (alias != null && !alias.isBlank()) {
            return alias.trim();
        }
        return clientProfileRepository.findDisplayName(booking.getClientUserId());
    }

    private static String referenceFor(String bookingId) {
        if (bookingId == null || bookingId.isEmpty()) {
            return "-";
        }
        String tail = bookingId.length() >= 6 ? bookingId.substring(bookingId.length() - 6) : bookingId;
        return tail.toUpperCase();
    }

    private static double round2(double value) {
        return Math.round(value * 100.0) / 100.0;
    }

    private static String formatAmount(double value) {
        return BigDecimal.valueOf(value).setScale(2, RoundingMode.HALF_UP).toPlainString();
    }
}
