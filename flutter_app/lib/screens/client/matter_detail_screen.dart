import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../core/theme.dart';
import '../../providers/matters_provider.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/matter_record_tile.dart';

class MatterDetailScreen extends StatefulWidget {
  final String matterId;

  const MatterDetailScreen({super.key, required this.matterId});

  @override
  State<MatterDetailScreen> createState() => _MatterDetailScreenState();
}

class _MatterDetailScreenState extends State<MatterDetailScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<MattersProvider>().loadRecords(widget.matterId);
    });
  }

  Future<void> _showAddRecordDialog() async {
    // Captured from the screen's context, not the dialog's: popping the dialog
    // deactivates its own context, so a messenger looked up after the pop would
    // throw instead of reporting the result.
    final messenger = ScaffoldMessenger.of(context);
    final titleController = TextEditingController();
    final descriptionController = TextEditingController();
    String selectedType = 'note';
    // Dialog-local state: the dialog is its own route, so the screen's setState
    // would not rebuild it.
    bool dialogSubmitting = false;
    bool dialogOpen = true;
    String? inlineError;

    try {
      await showDialog<void>(
        context: context,
        // The add is on the wire, so the dialog stays until it settles; the
        // barrier and Cancel are inert while it runs.
        barrierDismissible: false,
        builder: (dialogContext) => StatefulBuilder(
          builder: (builderContext, setDialogState) {
            void updateDialog(VoidCallback update) {
              if (!dialogOpen || !builderContext.mounted) return;
              setDialogState(update);
            }

            Future<void> submit() async {
              // Single-flight guard: a second tap while the first record is
              // still on the wire would create a second record.
              if (dialogSubmitting) return;

              final title = titleController.text.trim();
              if (title.isEmpty) {
                messenger.showSnackBar(
                  const SnackBar(content: Text('Please enter a title')),
                );
                return;
              }

              final clientUid = context.read<AuthProvider>().user?.uid ?? '';
              if (clientUid.isEmpty) {
                updateDialog(() {
                  inlineError =
                      'Your session has expired. Please sign in again and retry.';
                });
                return;
              }
              final mattersProvider = context.read<MattersProvider>();
              final description = descriptionController.text.trim();

              updateDialog(() {
                dialogSubmitting = true;
                inlineError = null;
              });

              try {
                await mattersProvider.addRecord(
                  matterId: widget.matterId,
                  type: selectedType,
                  title: title,
                  description: description.isEmpty ? null : description,
                  createdBy: clientUid,
                );
              } catch (error) {
                // addRecord rethrows; the dialog stays open so the entry can be
                // corrected, and the server's own sentence says what it refused.
                updateDialog(() {
                  dialogSubmitting = false;
                  inlineError =
                      'The record could not be added. ${_errorSentence(error)}';
                });
                return;
              }

              if (!builderContext.mounted) return;
              updateDialog(() => dialogSubmitting = false);
              Navigator.of(builderContext).pop();
              messenger.showSnackBar(
                const SnackBar(
                  content: Text('Record added successfully'),
                  backgroundColor: AppTheme.green,
                ),
              );
            }

            return AlertDialog(
              title: const Text('Add Record'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<String>(
                      value: selectedType,
                      decoration: const InputDecoration(labelText: 'Type'),
                      items: const [
                        DropdownMenuItem(value: 'note', child: Text('Note')),
                        DropdownMenuItem(value: 'task', child: Text('Task')),
                        DropdownMenuItem(value: 'advice', child: Text('Advice')),
                        DropdownMenuItem(value: 'document_request', child: Text('Document Request')),
                        DropdownMenuItem(value: 'timeline', child: Text('Timeline')),
                      ],
                      onChanged: dialogSubmitting
                          ? null
                          : (value) {
                              updateDialog(() {
                                selectedType = value!;
                              });
                            },
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      key: const Key('matter_record_title'),
                      controller: titleController,
                      enabled: !dialogSubmitting,
                      decoration: const InputDecoration(
                        labelText: 'Title',
                        hintText: 'Enter title',
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: descriptionController,
                      enabled: !dialogSubmitting,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: 'Description (Optional)',
                        hintText: 'Enter description',
                      ),
                    ),
                    if (inlineError != null) ...[
                      const SizedBox(height: 16),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.red.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.red.withValues(alpha: 0.3)),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(
                              Icons.error_outline,
                              size: 18,
                              color: Colors.red,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                inlineError!,
                                style: const TextStyle(
                                  color: Colors.red,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: dialogSubmitting
                      ? null
                      : () => Navigator.of(dialogContext).pop(),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  key: const Key('matter_record_submit'),
                  // Inert while the request is in flight, so a double tap cannot
                  // create two records.
                  onPressed: dialogSubmitting ? null : submit,
                  child: dialogSubmitting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor:
                                AlwaysStoppedAnimation<Color>(AppTheme.saffron),
                          ),
                        )
                      : const Text('Add'),
                ),
              ],
            );
          },
        ),
      );
    } finally {
      // A request that lands after the dialog is gone must not touch it.
      dialogOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final mattersProvider = context.watch<MattersProvider>();
    final records = mattersProvider.records[widget.matterId] ?? [];

    // A reload can race the open, so the id this screen was pushed with may no
    // longer be in the list. firstWhere threw a StateError there and broke the
    // whole screen, so a missing matter gets an explanation instead of a red
    // error page.
    final matches =
        mattersProvider.matters.where((m) => m.id == widget.matterId);
    if (matches.isEmpty) {
      return _buildUnavailableMatter();
    }
    final matter = matches.first;

    return Scaffold(
      appBar: AppBar(
        title: Text(matter.title),
        backgroundColor: AppTheme.saffron,
        foregroundColor: Colors.white,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: 'Back to My Matters',
          // Reached from the workspace with a plain `go`, so there may be no
          // route to pop; fall back to the list instead of stranding the user.
          onPressed: () =>
              context.canPop() ? context.pop() : context.go('/workspace'),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.home_outlined),
            tooltip: 'Home',
            onPressed: () => context.go('/home'),
          ),
          IconButton(
            key: const Key('matter_edit_button'),
            icon: const Icon(Icons.edit),
            tooltip: 'Edit matter',
            onPressed: () => _showEditMatterDialog(matter),
          ),
        ],
      ),
      body: Column(
        children: [
          _buildMatterInfo(matter),
          const Divider(),
          Expanded(
            child: records.isEmpty
                ? const Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.timeline, size: 64, color: Colors.grey),
                        SizedBox(height: 16),
                        Text(
                          'No records yet',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                        SizedBox(height: 8),
                        Text(
                          'Add notes, tasks, or advice',
                          style: TextStyle(color: Colors.grey),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    itemCount: records.length,
                    itemBuilder: (context, index) {
                      return MatterRecordTile(record: records[index]);
                    },
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('matter_add_record_button'),
        onPressed: _showAddRecordDialog,
        backgroundColor: AppTheme.saffron,
        icon: const Icon(Icons.add),
        label: const Text('Add Record'),
      ),
    );
  }

  Widget _buildMatterInfo(matter) {
    return Container(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      matter.practiceArea,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.saffron,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${matter.state} • ${matter.language}',
                      style: TextStyle(color: Colors.grey[600]),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(
                      color: _getUrgencyColor(matter.urgency).withOpacity(0.1),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(
                      matter.urgency.toUpperCase(),
                      style: TextStyle(
                        color: _getUrgencyColor(matter.urgency),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (matter.hasConflict) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.red.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.warning, size: 14, color: Colors.red),
                          SizedBox(width: 4),
                          Text(
                            'Conflict',
                            style: TextStyle(
                              color: Colors.red,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
          if (matter.cnrNumber != null) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                const Icon(Icons.tag, size: 16, color: AppTheme.navy),
                const SizedBox(width: 8),
                Text(
                  'CNR: ${matter.cnrNumber}',
                  style: const TextStyle(fontWeight: FontWeight.w500),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _showEditMatterDialog(matter) async {
    // Captured from the screen's context, not the dialog's: the dialog route is
    // deactivated by the pop, so a messenger looked up afterwards would throw.
    final messenger = ScaffoldMessenger.of(context);
    final cnrController = TextEditingController(text: matter.cnrNumber ?? '');
    bool conflictValue = matter.hasConflict == true;
    // Dialog-local state: the dialog is its own route, so the screen's setState
    // would not rebuild it.
    bool dialogSubmitting = false;
    bool dialogOpen = true;
    String? inlineError;

    try {
      await showDialog<void>(
        context: context,
        // The save is on the wire, so the dialog stays until it settles; it
        // closes itself on success and stays put, with the reason, on failure.
        barrierDismissible: false,
        builder: (dialogContext) => StatefulBuilder(
          builder: (builderContext, setDialogState) {
            void updateDialog(VoidCallback update) {
              if (!dialogOpen || !builderContext.mounted) return;
              setDialogState(update);
            }

            // One path for Save and the conflict switch, so neither can pop
            // the dialog and claim an update the server refused.
            Future<bool> applyEdit({
              String? cnrNumber,
              bool? hasConflict,
            }) async {
              if (dialogSubmitting) return false;

              updateDialog(() {
                dialogSubmitting = true;
                inlineError = null;
              });

              final mattersProvider = context.read<MattersProvider>();
              try {
                await mattersProvider.updateMatter(
                  matterId: matter.id,
                  cnrNumber: cnrNumber,
                  hasConflict: hasConflict,
                );
              } catch (error) {
                // updateMatter rethrows; the dialog stays open so the value can
                // be corrected and saved again.
                updateDialog(() {
                  dialogSubmitting = false;
                  inlineError =
                      'The matter was not updated. ${_errorSentence(error)}';
                });
                return false;
              }

              if (!builderContext.mounted) return true;
              updateDialog(() => dialogSubmitting = false);
              Navigator.of(builderContext).pop();
              messenger.showSnackBar(
                const SnackBar(
                  content: Text('Matter updated successfully'),
                  backgroundColor: AppTheme.green,
                ),
              );
              return true;
            }

            return AlertDialog(
              title: const Text('Edit Matter'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    key: const Key('matter_edit_cnr'),
                    controller: cnrController,
                    enabled: !dialogSubmitting,
                    decoration: const InputDecoration(
                      labelText: 'CNR Number',
                      hintText: 'Enter CNR number',
                    ),
                  ),
                  const SizedBox(height: 16),
                  SwitchListTile(
                    title: const Text('Has Conflict'),
                    value: conflictValue,
                    // The switch used to fire the update and close the dialog
                    // without awaiting it, so a refusal was silent. It now takes
                    // the same path as Save.
                    onChanged: dialogSubmitting
                        ? null
                        : (value) async {
                            final previous = conflictValue;
                            updateDialog(() => conflictValue = value);
                            final ok = await applyEdit(hasConflict: value);
                            // A refused change must not leave the switch showing
                            // the value the server did not store.
                            if (!ok) {
                              updateDialog(() => conflictValue = previous);
                            }
                          },
                  ),
                  if (inlineError != null) ...[
                    const SizedBox(height: 16),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.red.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.red.withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.error_outline,
                            size: 18,
                            color: Colors.red,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              inlineError!,
                              style: const TextStyle(
                                color: Colors.red,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
              actions: [
                TextButton(
                  onPressed: dialogSubmitting
                      ? null
                      : () => Navigator.of(dialogContext).pop(),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  key: const Key('matter_edit_save'),
                  onPressed: dialogSubmitting
                      ? null
                      : () {
                          final cnr = cnrController.text.trim();
                          applyEdit(cnrNumber: cnr.isEmpty ? null : cnr);
                        },
                  child: dialogSubmitting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor:
                                AlwaysStoppedAnimation<Color>(AppTheme.saffron),
                          ),
                        )
                      : const Text('Save'),
                ),
              ],
            );
          },
        ),
      );
    } finally {
      // A request that lands after the dialog is gone must not touch it.
      dialogOpen = false;
    }
  }

  /// The server writes the actionable part of a failure into `message`; the
  /// provider only wraps it in an Exception, so the prefix is stripped rather
  /// than showing the user a raw exception string.
  String _errorSentence(Object error) {
    final sentence = error.toString().replaceFirst('Exception: ', '').trim();
    return sentence.isEmpty
        ? 'Please check the details and try again.'
        : sentence;
  }

  /// The matter is no longer in the loaded list (a reload raced the open, or it
  /// was archived elsewhere), so the detail view explains that and offers a way
  /// back instead of letting firstWhere fail.
  Widget _buildUnavailableMatter() {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Matter'),
        backgroundColor: AppTheme.saffron,
        foregroundColor: Colors.white,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: 'Back to My Matters',
          onPressed: () =>
              context.canPop() ? context.pop() : context.go('/workspace'),
        ),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.folder_off, size: 64, color: Colors.grey),
              const SizedBox(height: 16),
              const Text(
                'This matter is no longer available',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              const Text(
                'It may have been removed or archived. Your other matters are '
                'still in My Matters.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey),
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: () => context.go('/workspace'),
                child: const Text('Back to My Matters'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Color _getUrgencyColor(String urgency) {
    switch (urgency) {
      case 'low':
        return Colors.green;
      case 'medium':
        return Colors.orange;
      case 'high':
        return Colors.deepOrange;
      case 'critical':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }
}
