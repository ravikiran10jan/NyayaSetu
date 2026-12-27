import 'package:flutter/material.dart';
import '../core/theme.dart';

class BookingStatusChip extends StatelessWidget {
  final String status;

  const BookingStatusChip({super.key, required this.status});

  Color get _color {
    switch (status) {
      case 'requested':
        return Colors.orange;
      case 'accepted':
        return Colors.blue;
      case 'completed':
        return AppTheme.green;
      case 'cancelled':
        return Colors.red;
      // Review item 1052: a declined request used to fall through to the
      // default grey, which read as "unknown" rather than as an outcome.
      case 'declined':
        return Colors.deepOrange;
      // Review items 1060 and 1064: a slot that passed without the
      // consultation happening is "missed". It is not red, which is already
      // spoken for by cancelled, and not green, which reads as done.
      case 'missed':
        return const Color(0xFF8A6D3B);
      default:
        return Colors.grey;
    }
  }

  String get _label {
    switch (status) {
      case 'requested':
        return 'Requested';
      case 'accepted':
        return 'Accepted';
      case 'completed':
        return 'Completed';
      case 'cancelled':
        return 'Cancelled';
      case 'declined':
        return 'Declined';
      // The word the client and the advocate both read for a passed slot.
      case 'missed':
        return 'Missed';
      default:
        return status;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: _color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _color.withOpacity(0.3)),
      ),
      child: Text(
        _label,
        style: TextStyle(
          color: _color,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
