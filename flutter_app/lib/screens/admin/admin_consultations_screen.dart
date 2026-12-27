import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/theme.dart';
import '../../services/admin_api_service.dart';
import '../../services/auth_service.dart';
import '../../widgets/booking_status_chip.dart';

/// Every consultation on the platform, filterable by status (defect 1036).
///
/// Staff need this to trace a complaint about a specific booking, so each row
/// carries the advocate id and the client's email rather than display names
/// alone — those are what the backend joins on.
class AdminConsultationsScreen extends StatefulWidget {
  const AdminConsultationsScreen({super.key});

  @override
  State<AdminConsultationsScreen> createState() =>
      _AdminConsultationsScreenState();
}

class _AdminConsultationsScreenState extends State<AdminConsultationsScreen> {
  /// Null is "All": the endpoint treats a missing `status` as unfiltered.
  static const List<String?> _statusFilters = [
    null,
    'requested',
    'accepted',
    'completed',
    'cancelled',
  ];

  late final AdminApiService _service;
  static final DateFormat _dateFormat = DateFormat('d MMM yyyy, h:mm a');

  List<AdminConsultation> _consultations = const [];
  String? _status;
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _service = AdminApiService(AuthService());
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final consultations = await _service.getConsultations(status: _status);
      if (!mounted) return;
      setState(() {
        _consultations = consultations;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
      });
    }
  }

  void _selectStatus(String? status) {
    if (status == _status) return;
    setState(() => _status = status);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Consultations'),
        backgroundColor: AppTheme.saffron,
        foregroundColor: Colors.white,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: 'Back',
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        actions: [
          IconButton(
            onPressed: _isLoading ? null : _load,
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
          ),
        ],
      ),
      body: Column(
        children: [
          _buildFilterBar(),
          if (_isLoading && _consultations.isNotEmpty)
            const LinearProgressIndicator(minHeight: 2),
          const Divider(height: 1),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildFilterBar() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _statusFilters.map(_buildFilterChip).toList(),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            _status == null
                ? '${_consultations.length} consultations'
                : '${_consultations.length} $_status consultations',
            style: TextStyle(fontSize: 12, color: Colors.grey[600]),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String? status) {
    final label = status == null
        ? 'All'
        : status[0].toUpperCase() + status.substring(1);
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: FilterChip(
        label: Text(label),
        selected: _status == status,
        onSelected: (selected) => _selectStatus(selected ? status : null),
        selectedColor: AppTheme.saffron.withOpacity(0.2),
        checkmarkColor: AppTheme.saffron,
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading && _consultations.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return _buildMessage(
        icon: Icons.cloud_off,
        title: 'Could not load consultations',
        body: _error!,
        onRetry: _load,
      );
    }

    if (_consultations.isEmpty) {
      return _buildMessage(
        icon: Icons.event_busy_outlined,
        title: _status == null
            ? 'No consultations yet'
            : 'No $_status consultations',
        body: _status == null
            ? 'Client bookings will appear here as soon as they are created.'
            : 'Try "All" to see consultations in other states.',
        onRetry: _status == null ? _load : () => _selectStatus(null),
        retryLabel: _status == null ? 'Retry' : 'Show all',
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        itemCount: _consultations.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (context, index) =>
            _buildConsultationCard(_consultations[index]),
      ),
    );
  }

  Widget _buildConsultationCard(AdminConsultation consultation) {
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.grey.shade300),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    consultation.advocateName.isEmpty
                        ? 'Advocate not named'
                        : consultation.advocateName,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                BookingStatusChip(status: consultation.status),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                _buildModeBadge(consultation),
                const SizedBox(width: 10),
                Icon(Icons.schedule, size: 14, color: Colors.grey[600]),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    _formatScheduled(consultation),
                    style: TextStyle(fontSize: 12, color: Colors.grey[700]),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            _buildDetailRow('Advocate ID', consultation.lawyerId),
            _buildDetailRow(
              'Client email',
              consultation.clientEmail.isEmpty
                  ? 'Not provided'
                  : consultation.clientEmail,
            ),
            if (consultation.clientId.isNotEmpty)
              _buildDetailRow('Client ID', consultation.clientId),
            const SizedBox(height: 6),
            Text(
              'Ref ${consultation.reference}',
              style: TextStyle(fontSize: 11, color: Colors.grey[600]),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildModeBadge(AdminConsultation consultation) {
    final isCall = consultation.mode == 'call';
    final color = isCall ? AppTheme.navy : AppTheme.saffron;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isCall ? Icons.call_outlined : Icons.chat_outlined,
            size: 12,
            color: color,
          ),
          const SizedBox(width: 4),
          Text(
            consultation.modeLabel,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  String _formatScheduled(AdminConsultation consultation) {
    final start = consultation.scheduledStartsAt;
    if (start == null) return 'Schedule not recorded';
    return _dateFormat.format(start.toLocal());
  }

  Widget _buildDetailRow(String label, String value) {
    if (value.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 96,
            child: Text(
              label,
              style: TextStyle(fontSize: 12, color: Colors.grey[600]),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMessage({
    required IconData icon,
    required String title,
    required String body,
    required VoidCallback onRetry,
    String retryLabel = 'Retry',
  }) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 56, color: Colors.grey[400]),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              body,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, color: Colors.grey[600], height: 1.4),
            ),
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh, size: 18),
              label: Text(retryLabel),
            ),
          ],
        ),
      ),
    );
  }
}
