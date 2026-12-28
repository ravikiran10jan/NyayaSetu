package com.nyayasetu.service;

import com.nyayasetu.model.AdvocateBooking;
import com.nyayasetu.model.Lawyer;

import java.math.BigDecimal;
import java.math.RoundingMode;

/**
 * The one place a consultation's billable minutes and rate are decided.
 *
 * Review item 1070: the client's charge and the advocate's earnings were priced
 * from different sources. The client read the rate frozen on the booking
 * ({@code appliedRatePerMinute}); the advocate wallet and the admin summary read
 * the advocate's current profile rate. A consultation booked before that frozen
 * field existed therefore showed "the charge was not reported" to the client and
 * INR 600 of revenue to the advocate.
 *
 * The frozen rate is authoritative when it is present, because it is what the
 * client was actually quoted. The profile rate is the fallback for older
 * bookings, which is the figure the advocate side has always used - so the
 * fallback makes the two agree rather than inventing a third answer.
 *
 * Charge and earnings are deliberately separate: a free-first consultation is
 * charged at zero but the advocate's revenue figure is out of scope here and
 * still follows the stored rate, so existing balances are not rewritten by a
 * reporting fix.
 */
final class ConsultationPricing {

    private ConsultationPricing() {
    }

    /** Whole minutes, floored at zero: an empty or inverted slot is not billable time. */
    static int durationMinutes(AdvocateBooking booking) {
        Long start = booking.getScheduledStartsAt();
        Long end = booking.getScheduledEndsAt();
        if (start == null || end == null || end <= start) {
            return 0;
        }
        return (int) ((end - start) / 60000L);
    }

    /**
     * The rate the CLIENT is charged. A free first consultation is always 0.0,
     * whatever the stored rate says, so the free promise cannot be broken by a
     * stale field.
     */
    static double chargeRatePerMinute(AdvocateBooking booking, Lawyer lawyer, boolean freeFirst) {
        if (freeFirst) {
            return 0.0;
        }
        return settledRatePerMinute(booking, lawyer);
    }

    /** The rate the ADVOCATE's revenue is derived from. */
    static double earningRatePerMinute(AdvocateBooking booking, Lawyer lawyer) {
        return settledRatePerMinute(booking, lawyer);
    }

    /** Frozen booking rate first, then the advocate's advertised rate for the mode. */
    private static double settledRatePerMinute(AdvocateBooking booking, Lawyer lawyer) {
        Double applied = booking.getAppliedRatePerMinute();
        if (applied != null && applied > 0) {
            return applied;
        }
        if (lawyer == null) {
            return 0.0;
        }
        Double advertised = "call".equalsIgnoreCase(booking.getMode())
                ? lawyer.getCallRatePerMinute()
                : lawyer.getChatRatePerMinute();
        return advertised != null && advertised > 0 ? advertised : 0.0;
    }

    static double chargeAmount(int minutes, double rate, boolean freeFirst) {
        if (freeFirst) {
            return 0.0;
        }
        return round2(minutes * rate);
    }

    static double round2(double value) {
        return Math.round(value * 100.0) / 100.0;
    }

    static String money(double value) {
        return BigDecimal.valueOf(round2(value)).setScale(2, RoundingMode.HALF_UP).toPlainString();
    }
}
