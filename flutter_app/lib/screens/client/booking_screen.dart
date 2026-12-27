import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../../core/theme.dart';
import '../../models/consultation_pricing.dart';
import '../../providers/advocates_provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/bookings_provider.dart';
import '../../services/api_service.dart';
import '../../services/auth_service.dart';
import '../../widgets/primary_button.dart';

class BookingScreen extends StatefulWidget {
  final String advocateId;
  final String advocateName;
  final String initialMode;

  const BookingScreen({
    super.key,
    required this.advocateId,
    required this.advocateName,
    this.initialMode = 'chat',
  });

  @override
  State<BookingScreen> createState() => _BookingScreenState();
}

class _BookingScreenState extends State<BookingScreen> {
  final ApiService _apiService = ApiService(AuthService());
  String _mode = 'chat';
  DateTime? _selectedDateTime;
  final _clientNoteController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _isSubmitting = false;

  /// The one answer that drives the charges card, the charge basis line and the
  /// free-first banner. Review item 1048: eligibility is decided by the server,
  /// not by this screen, so the three places cannot disagree with each other or
  /// with the advocate's current settings.
  ConsultationPricing? _pricing;
  bool _isPricingLoading = true;
  String? _pricingError;

  /// Incremented per request, so a slow reply for the previous mode cannot
  /// overwrite the answer for the mode now selected.
  int _pricingRequest = 0;

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
    _fetchPricing(notify: false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final advocates = context.read<AdvocatesProvider>();
      // Only the practice area is read from the directory here. The charges are
      // never taken from this cache: that is what kept showing the charged rate
      // after an advocate enabled their free first consultation. When the list
      // is already loaded it is refreshed so the area cannot be stale either.
      if (advocates.advocates.isEmpty && !advocates.isLoading) {
        advocates.loadAdvocates();
      } else if (advocates.advocates.isNotEmpty) {
        advocates.refreshAdvocates();
      }
    });
  }

  @override
  void dispose() {
    _clientNoteController.dispose();
    super.dispose();
  }

  String _message(Object error) =>
      error.toString().replaceFirst('Exception: ', '').trim();

  /// Always asks the server, on open and on every mode toggle. There are only
  /// three states: loading, loaded, failed. A failure is never rendered as a
  /// free consultation.
  Future<void> _fetchPricing({bool notify = true}) async {
    final request = ++_pricingRequest;
    if (notify) {
      setState(() {
        _isPricingLoading = true;
        _pricingError = null;
      });
    }
    try {
      final pricing = await _apiService.getConsultationPricing(
        widget.advocateId,
      );
      if (!mounted || request != _pricingRequest) return;
      setState(() {
        _pricing = pricing;
        _pricingError = null;
        _isPricingLoading = false;
      });
    } catch (error) {
      if (!mounted || request != _pricingRequest) return;
      setState(() {
        _pricing = null;
        _pricingError = _message(error);
        _isPricingLoading = false;
      });
    }
  }

  void _setMode(String mode) {
    if (mode == _mode) return;
    setState(() {
      _mode = mode;
      // Nothing about the old mode survives the toggle: the notice, the rate and
      // the banner all come from the answer for the mode now selected.
      _pricing = null;
      _isPricingLoading = true;
      _pricingError = null;
    });
    _fetchPricing();
  }

  Future<void> _selectDateTime(BuildContext context) async {
    final now = DateTime.now();
    final minDate = now.add(const Duration(minutes: 15));
    final maxDate = now.add(const Duration(days: 90));

    // Offer the next quarter hour that is comfortably past the booking floor.
    // Suggesting a slot only just beyond 15 minutes is fragile: it drifts back
    // inside the rolling floor while the form is being completed, so the server
    // rejects a slot the client had already accepted ("Scheduled time must be
    // between 15 minutes and 90 days from now"). Keeping the full DateTime also
    // preserves the day when the suggestion rolls past midnight.
    final earliest = now.add(const Duration(minutes: 30));
    final suggested = DateTime(
      earliest.year,
      earliest.month,
      earliest.day,
      earliest.hour,
      earliest.minute,
    ).add(Duration(minutes: 15 - (earliest.minute % 15)));

    final date = await showDatePicker(
      context: context,
      initialDate: suggested,
      firstDate: minDate,
      lastDate: maxDate,
    );

    if (date == null || !mounted) return;

    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(suggested),
    );

    if (time == null || !mounted) return;

    final selected = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );

    if (selected.isBefore(minDate)) {
      // Name the earliest bookable slot so the rejection is actionable.
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Please select a time at least 15 minutes from now. The earliest '
            'slot is ${DateFormat('EEE, MMM d, h:mm a').format(minDate)}.',
          ),
        ),
      );
      return;
    }

    if (selected.isAfter(maxDate)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a date within 90 days')),
      );
      return;
    }

    setState(() {
      _selectedDateTime = selected;
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    if (_selectedDateTime == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a date and time')),
      );
      return;
    }

    // The valid window moves while the form is being filled in, so re-check the
    // chosen slot here rather than trusting the check made when it was picked.
    final earliestSlot = DateTime.now().add(const Duration(minutes: 15));
    if (_selectedDateTime!.isBefore(earliestSlot)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'That slot has passed. Please pick a time from '
            '${DateFormat('EEE, MMM d, h:mm a').format(earliestSlot)} onwards.',
          ),
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    final authProvider = context.read<AuthProvider>();
    final bookingsProvider = context.read<BookingsProvider>();

    String practiceArea = '';
    for (final a in context.read<AdvocatesProvider>().advocates) {
      if (a.id == widget.advocateId) {
        practiceArea = a.practiceArea;
        break;
      }
    }

    try {
      await bookingsProvider.createBooking(
        advocateId: widget.advocateId,
        advocateName: widget.advocateName,
        clientId: authProvider.user!.uid,
        mode: _mode,
        scheduledStartsAt: _selectedDateTime!,
        clientNote: _clientNoteController.text.isNotEmpty
            ? _clientNoteController.text
            : null,
        practiceArea: practiceArea,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Booking submitted successfully'),
            backgroundColor: AppTheme.green,
          ),
        );
        context.go('/consultations');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to create booking: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Book Consultation'),
        backgroundColor: AppTheme.saffron,
        foregroundColor: Colors.white,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: 'Back to Advocates',
          onPressed: () =>
              context.canPop() ? context.pop() : context.go('/advocates'),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.home_outlined),
            tooltip: 'Home',
            onPressed: () => context.go('/home'),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildAdvocateInfo(),
              const SizedBox(height: 24),
              const Text(
                'Consultation Mode',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              ToggleButtons(
                onPressed: (index) => _setMode(index == 0 ? 'chat' : 'call'),
                isSelected: [_mode == 'chat', _mode == 'call'],
                constraints: BoxConstraints(
                  minWidth: (MediaQuery.of(context).size.width - 32 - 24) / 2,
                ),
                children: const [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.chat),
                      SizedBox(width: 8),
                      Text('Chat'),
                    ],
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.call),
                      SizedBox(width: 8),
                      Text('Call'),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _buildCharges(),
              const SizedBox(height: 24),
              const Text(
                'Schedule Date & Time',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              InkWell(
                onTap: () => _selectDateTime(context),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.grey),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.calendar_today, color: AppTheme.saffron),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          _selectedDateTime != null
                              ? DateFormat('EEE, MMM d, yyyy • h:mm a').format(_selectedDateTime!)
                              : 'Select date and time',
                          style: TextStyle(
                            color: _selectedDateTime != null ? Colors.black : Colors.grey,
                          ),
                        ),
                      ),
                      const Icon(Icons.arrow_drop_down),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Must be between 15 minutes and 90 days from now',
                style: TextStyle(fontSize: 12, color: Colors.grey[600]),
              ),
              const SizedBox(height: 24),
              const Text(
                'Client Note (Optional)',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _clientNoteController,
                maxLines: 4,
                decoration: const InputDecoration(
                  hintText: 'Describe your legal issue briefly...',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 20),
              _buildChargeBasis(),
              const SizedBox(height: 6),
              Text(
                'Charges shown are the rate this advocate states. No '
                'payment is collected in this app yet: nothing is charged to a '
                'card, UPI or wallet here.',
                style: TextStyle(
                  fontSize: 11,
                  color: Colors.grey[600],
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 16),
              PrimaryButton(
                text: 'Submit Booking',
                isLoading: _isSubmitting,
                onPressed: _submit,
              ),
            ],
          ),
        ),
      ),
    );
  }

  String get _modeLabel => _mode == 'call' ? 'Call' : 'Chat';

  /// Chat and call carry different rates, so every figure on this screen is read
  /// through the mode that is currently selected.
  Widget _buildCharges() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$_modeLabel charges',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            ..._buildChargeBody(),
          ],
        ),
      ),
    );
  }

  /// Three states only: loading, loaded, failed. A failed read says so and
  /// offers Retry; it never falls through to a free consultation.
  List<Widget> _buildChargeBody() {
    if (_isPricingLoading) {
      return [
        Row(
          children: [
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Checking this advocate\'s current charges…',
                style: TextStyle(fontSize: 13, color: Colors.grey[700]),
              ),
            ),
          ],
        ),
      ];
    }

    if (_pricingError != null) {
      return [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.error_outline, size: 18, color: Colors.red),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                _pricingError!,
                style: const TextStyle(fontSize: 13, height: 1.4),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'The charges could not be confirmed, so the first consultation is not '
          'shown as free. Retry before submitting if the price matters to you.',
          style: TextStyle(fontSize: 12, color: Colors.grey[700], height: 1.4),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: () => _fetchPricing(),
            icon: const Icon(Icons.refresh, size: 18),
            label: const Text('Retry'),
          ),
        ),
      ];
    }

    final pricing = _pricing;
    if (pricing == null) {
      // Unreachable by construction, but the screen must not invent a price if
      // a future edit leaves it in this state.
      return [
        Text(
          'Charges are not confirmed yet.',
          style: TextStyle(fontSize: 13, color: Colors.grey[700], height: 1.4),
        ),
      ];
    }

    final widgets = <Widget>[];
    final rate = pricing.effectiveRateFor(_mode);
    final afterRate = pricing.standardRateFor(_mode);

    if (pricing.isFreeForMode) {
      widgets.add(
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            const Text(
              '₹0',
              style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 4, left: 4),
              child: Text(
                afterRate > 0
                    ? 'first consultation · ₹${afterRate.toStringAsFixed(0)}/min after that'
                    : 'first consultation',
                style: TextStyle(fontSize: 13, color: Colors.grey[700]),
              ),
            ),
          ],
        ),
      );
      widgets.add(const SizedBox(height: 12));
      widgets.add(_freeFirstBanner(afterRate));
    } else if (rate > 0) {
      widgets.add(
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              '₹${rate.toStringAsFixed(0)}',
              style: const TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.bold,
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 4, left: 4),
              child: Text(
                '/min · $_modeLabel',
                style: TextStyle(fontSize: 13, color: Colors.grey[700]),
              ),
            ),
          ],
        ),
      );
      if (pricing.freeFirstConsultation) {
        widgets.add(const SizedBox(height: 12));
        widgets.add(
          _pricingNote(
            pricing.freeFirstReason ??
                'This advocate offers a free first consultation, but it does '
                    'not apply to this booking, so the rate above is charged.',
          ),
        );
      }
    } else {
      widgets.add(
        Text(
          'This advocate has not published a per-minute charge yet. Confirm the '
          'fee with them before the consultation.',
          style: TextStyle(fontSize: 13, color: Colors.grey[700], height: 1.4),
        ),
      );
    }

    final otherRate = pricing.standardRateFor(_mode == 'call' ? 'chat' : 'call');
    if (otherRate > 0) {
      widgets.add(const SizedBox(height: 12));
      widgets.add(
        Text(
          '${_mode == 'call' ? 'Chat' : 'Call'} rate is '
          '₹${otherRate.toStringAsFixed(0)}/min',
          style: TextStyle(fontSize: 12, color: Colors.grey[600]),
        ),
      );
    }

    return widgets;
  }

  Widget _freeFirstBanner(double afterRate) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.green.withOpacity(0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppTheme.green.withOpacity(0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.card_giftcard, size: 18, color: AppTheme.green),
              SizedBox(width: 6),
              Text(
                'First consultation free',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: AppTheme.green,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            // No minutes limit is stored anywhere, so none is promised.
            afterRate > 0
                ? 'Afterwards ₹${afterRate.toStringAsFixed(0)}/min. The free '
                    'first consultation applies to your first consultation with '
                    'this advocate only; its length is agreed with them.'
                : 'The free first consultation applies to your first '
                    'consultation with this advocate only; its length is agreed '
                    'with them. This advocate has not published a rate for later '
                    'consultations yet.',
            style: TextStyle(fontSize: 12, color: Colors.grey[800], height: 1.4),
          ),
        ],
      ),
    );
  }

  Widget _pricingNote(String message) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.info_outline, size: 16, color: Colors.grey[700]),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            message,
            style: TextStyle(
              fontSize: 12,
              color: Colors.grey[700],
              height: 1.4,
            ),
          ),
        ),
      ],
    );
  }

  /// One line next to Submit restating what the booking will be charged at,
  /// taken from the same answer as the charges card so the two cannot disagree.
  Widget _buildChargeBasis() {
    final String basis;
    if (_isPricingLoading) {
      basis = 'Checking charges with the server…';
    } else if (_pricingError != null) {
      basis = 'Charges could not be confirmed';
    } else {
      final pricing = _pricing;
      final rate = pricing?.effectiveRateFor(_mode) ?? 0;
      final afterRate = pricing?.standardRateFor(_mode) ?? 0;
      if (pricing != null && pricing.isFreeForMode) {
        basis = afterRate > 0
            ? '$_modeLabel · first consultation free · '
                '₹${afterRate.toStringAsFixed(0)}/min after that'
            : '$_modeLabel · first consultation free';
      } else if (rate > 0) {
        basis = '$_modeLabel rate ₹${rate.toStringAsFixed(0)}/min';
      } else {
        basis = 'Rate on request';
      }
    }

    return Row(
      children: [
        const Icon(
          Icons.receipt_long_outlined,
          size: 16,
          color: AppTheme.saffron,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            basis,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }

  Widget _buildAdvocateInfo() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            CircleAvatar(
              radius: 28,
              backgroundColor: AppTheme.saffron,
              child: Text(
                _getInitials(widget.advocateName),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.advocateName,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Advocate',
                    style: TextStyle(color: Colors.grey[600]),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _getInitials(String name) {
    final parts = name.trim().split(' ');
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return name.isNotEmpty ? name[0].toUpperCase() : '?';
  }
}
