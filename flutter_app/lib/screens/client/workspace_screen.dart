import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../core/theme.dart';
import '../../core/constants.dart';
import '../../models/legal_matter.dart';
import '../../providers/matters_provider.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/app_scaffold.dart';

class WorkspaceScreen extends StatefulWidget {
  const WorkspaceScreen({super.key});

  @override
  State<WorkspaceScreen> createState() => _WorkspaceScreenState();
}

class _WorkspaceScreenState extends State<WorkspaceScreen> {
  final TextEditingController _titleController = TextEditingController();

  /// Stamp used by the per-matter summary line (Review item 1050): day, month
  /// and time are enough to tell one update from another.
  static final DateFormat _stampFormat = DateFormat('d MMM, h:mm a');

  /// True from the moment Create is tapped until the request settles. Both the
  /// dialog's button and the floating action read it, so repeat taps cannot
  /// enqueue concurrent creates (each success used to call Navigator.pop).
  bool _isSubmitting = false;

  /// True while the create dialog is on screen; stops the floating action from
  /// opening a second copy of it.
  bool _sheetOpen = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final provider = context.read<MattersProvider>();
      await provider.loadMatters();
      // Review item 1050: the summary lines quote the latest record, so the
      // records are fetched as soon as the list arrives. Done here rather than
      // in build so a rebuild never starts a request.
      if (!mounted) return;
      await _loadRecords(provider);
    });
  }

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  Future<void> _showCreateMatterDialog() async {
    if (_sheetOpen || _isSubmitting) return;

    _titleController.clear();
    String selectedArea = AppConstants.practiceAreas.first;
    String selectedState = AppConstants.indianStates.first;
    String selectedLanguage = AppConstants.languages.first;
    String selectedUrgency = 'medium';

    // Dialog-local state. The dialog is its own route, so the screen's
    // setState would not rebuild it.
    bool dialogSubmitting = false;
    bool dialogOpen = true;
    String? inlineError;

    setState(() => _sheetOpen = true);
    try {
      await showDialog<void>(
        context: context,
        // Progress, failures and retry all live inside the dialog, so it must
        // stay open until the request settles; the barrier cannot dismiss it.
        barrierDismissible: false,
        builder: (dialogContext) => StatefulBuilder(
          builder: (builderContext, setDialogState) {
            void updateDialog(VoidCallback update) {
              if (!dialogOpen || !builderContext.mounted) return;
              setDialogState(update);
            }

            Future<void> submit() async {
              // Single-flight guard: a second tap while the first request is
              // still running is ignored instead of starting another create.
              if (dialogSubmitting || _isSubmitting || !mounted) return;

              final title = _titleController.text.trim();
              if (title.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Please enter a title')),
                );
                return;
              }

              final authProvider = context.read<AuthProvider>();
              final mattersProvider = context.read<MattersProvider>();
              final clientId = authProvider.user?.uid ?? '';
              if (clientId.isEmpty) {
                updateDialog(() {
                  inlineError =
                      'Your session has expired. Please sign in again and retry.';
                });
                return;
              }

              // createMatter returns Future<void>, so remember what was already
              // in the list and pick the created row out of the refreshed list
              // afterwards. The id is never guessed.
              final knownIds = mattersProvider.matters
                  .map((matter) => matter.id)
                  .where((id) => id.isNotEmpty)
                  .toSet();

              updateDialog(() {
                dialogSubmitting = true;
                inlineError = null;
              });
              setState(() => _isSubmitting = true);

              String? createdId;
              Object? failure;
              try {
                await mattersProvider.createMatter(
                  title: title,
                  practiceArea: selectedArea,
                  state: selectedState,
                  language: selectedLanguage,
                  urgency: selectedUrgency,
                  clientId: clientId,
                );
                if (mounted) {
                  createdId =
                      _findCreatedMatterId(mattersProvider, knownIds, title);
                }
              } catch (e) {
                // createMatter rethrows; keep the dialog up and show the error
                // inline rather than propagating an unhandled async error.
                failure = e;
              } finally {
                // Always release the guard, on success and on failure alike.
                if (mounted) {
                  setState(() => _isSubmitting = false);
                }
                updateDialog(() => dialogSubmitting = false);
              }

              if (!mounted || !dialogOpen) return;

              if (failure != null) {
                updateDialog(() {
                  inlineError = _describeCreateFailure(failure!);
                });
                return;
              }

              final messenger = ScaffoldMessenger.of(context);
              Navigator.of(dialogContext).pop();

              if (createdId == null || createdId.isEmpty) {
                // No usable id: stay on the list. Pushing /matter/<empty> used
                // to land on a route-error screen with no chrome.
                messenger.showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Matter created, but its id was not returned. It is in your list.',
                    ),
                    backgroundColor: AppTheme.green,
                  ),
                );
                return;
              }

              messenger.showSnackBar(
                const SnackBar(
                  content: Text('Matter created successfully'),
                  backgroundColor: AppTheme.green,
                ),
              );
              // Only the id that came back from the reloaded list is used.
              context.push('/matter/${Uri.encodeComponent(createdId)}');
            }

            return PopScope(
              canPop: !dialogSubmitting,
              child: AlertDialog(
                title: const Text('Create New Matter'),
                content: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextField(
                        controller: _titleController,
                        decoration: const InputDecoration(
                          labelText: 'Title',
                          hintText: 'Enter matter title',
                        ),
                      ),
                      const SizedBox(height: 16),
                      DropdownButtonFormField<String>(
                        value: selectedArea,
                        decoration: const InputDecoration(labelText: 'Practice Area'),
                        items: AppConstants.practiceAreas.map((area) {
                          return DropdownMenuItem(value: area, child: Text(area));
                        }).toList(),
                        onChanged: (value) {
                          setDialogState(() {
                            selectedArea = value!;
                          });
                        },
                      ),
                      const SizedBox(height: 16),
                      DropdownButtonFormField<String>(
                        value: selectedState,
                        decoration: const InputDecoration(labelText: 'State'),
                        items: AppConstants.indianStates.map((state) {
                          return DropdownMenuItem(value: state, child: Text(state));
                        }).toList(),
                        onChanged: (value) {
                          setDialogState(() {
                            selectedState = value!;
                          });
                        },
                      ),
                      const SizedBox(height: 16),
                      DropdownButtonFormField<String>(
                        value: selectedLanguage,
                        decoration: const InputDecoration(labelText: 'Language'),
                        items: AppConstants.languages.map((lang) {
                          return DropdownMenuItem(value: lang, child: Text(lang));
                        }).toList(),
                        onChanged: (value) {
                          setDialogState(() {
                            selectedLanguage = value!;
                          });
                        },
                      ),
                      const SizedBox(height: 16),
                      DropdownButtonFormField<String>(
                        value: selectedUrgency,
                        decoration: const InputDecoration(labelText: 'Urgency'),
                        items: const [
                          DropdownMenuItem(value: 'low', child: Text('Low')),
                          DropdownMenuItem(value: 'medium', child: Text('Medium')),
                          DropdownMenuItem(value: 'high', child: Text('High')),
                          DropdownMenuItem(value: 'critical', child: Text('Critical')),
                        ],
                        onChanged: (value) {
                          setDialogState(() {
                            selectedUrgency = value!;
                          });
                        },
                      ),
                      if (inlineError != null) ...[
                        const SizedBox(height: 16),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.red.withOpacity(0.08),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.red.withOpacity(0.3)),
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
                    // Not dismissable while the request is in flight.
                    onPressed: dialogSubmitting
                        ? null
                        : () => Navigator.of(dialogContext).pop(),
                    child: const Text('Cancel'),
                  ),
                  ElevatedButton(
                    onPressed: dialogSubmitting ? null : submit,
                    child: dialogSubmitting
                        ? Row(
                            mainAxisSize: MainAxisSize.min,
                            children: const [
                              SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    AppTheme.saffron,
                                  ),
                                ),
                              ),
                              SizedBox(width: 8),
                              Text('Creating…'),
                            ],
                          )
                        : Text(inlineError == null ? 'Create' : 'Retry'),
                  ),
                ],
              ),
            );
          },
        ),
      );
    } finally {
      dialogOpen = false;
      if (mounted) {
        setState(() => _sheetOpen = false);
      }
    }
  }

  /// Resolves the id of the matter the backend just created: the only non-empty
  /// id in the reloaded list that was not there before the call. Returns null
  /// when the list did not gain a row (e.g. the reload failed), in which case
  /// the caller stays on the list instead of pushing a broken route.
  String? _findCreatedMatterId(
    MattersProvider provider,
    Set<String> knownIds,
    String title,
  ) {
    final created = provider.matters
        .where((matter) => matter.id.isNotEmpty && !knownIds.contains(matter.id))
        .toList();
    if (created.isEmpty) return null;

    // Prefer the row that carries the title we submitted, so a matter created
    // elsewhere in the meantime cannot be opened by mistake.
    final matching = created.where((matter) => matter.title == title).toList();
    final candidates = matching.isEmpty ? created : matching;
    candidates.sort((a, b) => b.createdAt.compareTo(a.createdAt));

    final id = candidates.first.id.trim();
    return id.isEmpty ? null : id;
  }

  String _describeCreateFailure(Object error) {
    final text = error.toString().replaceFirst('Exception: ', '').trim();
    if (text.isEmpty) {
      return 'Could not create the matter. Check your connection and retry.';
    }
    return 'Could not create the matter: $text';
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<MattersProvider>();

    return AppScaffold(
      currentIndex: 3,
      // Review item 1050: the section identity is spelled out inside the page
      // as well, so "My Matters" is not only an app-bar caption.
      title: 'My Matters',
      child: Column(
        children: [
          _buildSectionHeader(provider),
          Expanded(
            child: Stack(
              children: [
                _buildMattersList(provider),
                Positioned(
                  right: 16,
                  bottom: 16,
                  child: FloatingActionButton.extended(
                    onPressed: (_sheetOpen || _isSubmitting)
                        ? null
                        : _showCreateMatterDialog,
                    backgroundColor: AppTheme.saffron,
                    foregroundColor: AppTheme.white,
                    icon: _isSubmitting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor:
                                  AlwaysStoppedAnimation<Color>(Colors.white),
                            ),
                          )
                        : const Icon(Icons.add),
                    label: Text(_isSubmitting ? 'Creating…' : 'New Matter'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Review item 1050: makes "My Matters" the section's own identity and says
  /// what the section is for, so the tab is not just a list with a name.
  Widget _buildSectionHeader(MattersProvider provider) {
    final count = provider.matters.length;
    return Container(
      width: double.infinity,
      color: AppTheme.white,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.work_outline, size: 22, color: AppTheme.saffron),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Text(
                      'My Matters',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      count == 0
                          ? 'none yet'
                          : '$count matter${count == 1 ? '' : 's'}',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey[700],
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'A matter is one legal issue you are following. Its court '
                  "reference, notes, tasks and your advocate's updates all "
                  'stay together here.',
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.35,
                    color: Colors.grey[700],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMattersList(MattersProvider provider) {
    // createMatter also flips the provider's isLoading. While the dialog is
    // submitting, keep the list in place and let the dialog show progress
    // instead of swapping the whole page for a bare spinner.
    if (provider.isLoading && !_isSubmitting) {
      return const Center(child: CircularProgressIndicator());
    }

    final matters = provider.matters;

    // Only take the page over when there is nothing to fall back on; a failed
    // create or refresh must not blank out a list the user can still use.
    if (provider.error != null && matters.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 48, color: Colors.red),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(
                'Error: ${provider.error}',
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () => _refreshMatters(provider),
              child: const Text('Retry'),
            ),
          ],
        ),
      );
    }

    // Review item 1050: an empty list has to explain what a matter is for,
    // otherwise the section is an empty box with a button under it.
    if (matters.isEmpty) {
      return _buildEmptyState();
    }

    return RefreshIndicator(
      onRefresh: () => _refreshMatters(provider),
      child: ListView.builder(
        // Bottom padding clears the floating New Matter button, which used to
        // sit on top of the last card.
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        itemCount: matters.length,
        itemBuilder: (context, index) =>
            _buildMatterCard(context, provider, matters[index]),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 96),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.folder_open, size: 64, color: Colors.grey),
            const SizedBox(height: 16),
            const Text(
              'No matters yet',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              'A matter is one legal issue you are following, such as a '
              'property dispute or a family case. Creating one keeps its court '
              "reference, your notes, tasks and your advocate's updates in a "
              'single place, so you can come back to it instead of searching '
              'through chats.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey[700], height: 1.4),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: (_sheetOpen || _isSubmitting)
                  ? null
                  : _showCreateMatterDialog,
              icon: const Icon(Icons.add),
              label: const Text('Create your first matter'),
            ),
          ],
        ),
      ),
    );
  }

  /// One matter row. Review item 1050: the row states what the matter is
  /// (title, practice area, urgency and status) and where it currently stands,
  /// then opens the matter's own screen.
  Widget _buildMatterCard(
    BuildContext context,
    MattersProvider provider,
    LegalMatter matter,
  ) {
    final urgencyColor = _getUrgencyColor(matter.urgency);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _openMatter(context, matter),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: urgencyColor,
                    child: Icon(
                      _getUrgencyIcon(matter.urgency),
                      size: 18,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          matter.title,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          matter.practiceArea.isEmpty
                              ? 'Practice area not stated'
                              : matter.practiceArea,
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey[700],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right, color: Colors.grey),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _buildTag(
                    matter.status,
                    _getStatusColor(matter.status),
                  ),
                  Text(
                    '${matter.urgency.toUpperCase()} urgency',
                    style: TextStyle(
                      fontSize: 12,
                      color: urgencyColor,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (matter.hasConflict)
                    const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.warning, size: 16, color: Colors.red),
                        SizedBox(width: 4),
                        Text(
                          'Conflict flagged',
                          style: TextStyle(fontSize: 12, color: Colors.red),
                        ),
                      ],
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  const Icon(Icons.history, size: 14, color: Colors.grey),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      _lastRecordLabel(provider, matter),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.grey,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTag(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          color: color,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }

  /// Review item 1050: the summary line says where the matter stands. It only
  /// quotes a record once that matter's records are actually loaded, so the row
  /// never claims "no records" when the honest answer is "not fetched yet".
  String _lastRecordLabel(MattersProvider provider, LegalMatter matter) {
    final records = provider.records[matter.id.trim()];
    if (records == null) return 'Records not loaded yet';
    if (records.isEmpty) return 'No records yet';

    var latest = records.first;
    for (final record in records) {
      if (record.createdAt.isAfter(latest.createdAt)) latest = record;
    }
    final title = latest.title.trim();
    final label = title.isEmpty ? latest.type.replaceAll('_', ' ') : title;
    return 'Last record: $label · '
        '${_stampFormat.format(latest.createdAt.toLocal())}';
  }

  void _openMatter(BuildContext context, LegalMatter matter) {
    final matterId = matter.id.trim();
    if (matterId.isEmpty) {
      // An empty id routes to /matter/, which matches no route and renders an
      // error page with no app chrome.
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'This matter has no id yet. Refresh the list and try again.',
          ),
        ),
      );
      return;
    }
    context.push('/matter/${Uri.encodeComponent(matterId)}');
  }

  Future<void> _refreshMatters(MattersProvider provider) async {
    await provider.loadMatters();
    if (!mounted) return;
    await _loadRecords(provider);
  }

  /// Fetches the records the summary lines read, one matter at a time so a slow
  /// request cannot fan out into a burst of parallel calls. Matters already in
  /// the provider are skipped: their records were fetched on a previous pass.
  Future<void> _loadRecords(MattersProvider provider) async {
    for (final matter in List<LegalMatter>.from(provider.matters)) {
      if (!mounted) return;
      final matterId = matter.id.trim();
      if (matterId.isEmpty) continue;
      if (provider.records.containsKey(matterId)) continue;
      await provider.loadRecords(matterId);
    }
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

  IconData _getUrgencyIcon(String urgency) {
    switch (urgency) {
      case 'low':
        return Icons.trending_down;
      case 'medium':
        return Icons.trending_flat;
      case 'high':
        return Icons.trending_up;
      case 'critical':
        return Icons.error;
      default:
        return Icons.help;
    }
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'active':
        return Colors.blue;
      case 'resolved':
        return AppTheme.green;
      case 'archived':
        return Colors.grey;
      default:
        return Colors.grey;
    }
  }
}
