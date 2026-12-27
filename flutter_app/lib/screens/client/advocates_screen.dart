import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../core/theme.dart';
import '../../core/constants.dart';
import '../../providers/advocates_provider.dart';
import '../../widgets/advocate_card.dart';
import '../../widgets/app_scaffold.dart';

class AdvocatesScreen extends StatefulWidget {
  /// Practice area carried over from a Home card and applied on open.
  final String? initialPracticeArea;

  const AdvocatesScreen({super.key, this.initialPracticeArea});

  @override
  State<AdvocatesScreen> createState() => _AdvocatesScreenState();
}

class _AdvocatesScreenState extends State<AdvocatesScreen> {
  /// Review item 1066: the field kept its own text while Clear filters emptied
  /// the provider, so the search stayed on screen but no longer filtered
  /// anything. The box is now driven by [AdvocatesProvider.searchQuery] rather
  /// than holding independent state.
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final provider = context.read<AdvocatesProvider>();
      final area = widget.initialPracticeArea;
      if (area != null && area.isNotEmpty) {
        provider.setPracticeArea(area);
      } else {
        // The filter lives on the provider, so a selection made from a Home card
        // used to survive later visits and hide every advocate that matched no
        // area - an empty directory with no obvious cause. Opening the directory
        // without a requested area starts from All Areas.
        provider.setPracticeArea(null);
      }
      // Review item 1051: the directory always re-reads on open. A cached list
      // must not keep advertising a charge, an experience figure or a free-first
      // offer the advocate has since changed.
      provider.refreshAdvocates();
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AdvocatesProvider>();

    // Clear filters, the empty-state button and the field's own clear button all
    // end in the same place: the query is empty, so the text goes with it.
    if (_searchController.text != provider.searchQuery) {
      _searchController.value = TextEditingValue(
        text: provider.searchQuery,
        selection: TextSelection.collapsed(
          offset: provider.searchQuery.length,
        ),
      );
    }

    return AppScaffold(
      currentIndex: 1,
      title: 'Find Advocates',
      child: LayoutBuilder(
        builder: (context, constraints) {
          // The filter block is capped against the space this body actually has,
          // not against the window. With the keyboard up the window height does
          // not change while the body roughly halves, so a window-based cap
          // overflowed the column by 33pt and collapsed the results list to zero
          // height - searching for an advocate then showed nothing at all.
          // Measured: without this the keyboard-up body is 421pt against a
          // 454pt block, and the directory renders zero advocate cards.
          return Column(
            children: [
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: constraints.maxHeight * 0.52,
                ),
                child: _buildSearchAndFilters(provider),
              ),
              Expanded(
                child: _buildAdvocatesList(provider),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildSearchAndFilters(AdvocatesProvider provider) {
    return Container(
      color: Colors.white,
      // The height is bounded by the caller, against the space the body actually
      // has; this scrolls inside whatever it is given.
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              key: const Key('advocates_search'),
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Search advocates...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: provider.searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () => provider.setSearchQuery(''),
                      )
                    : null,
              ),
              onChanged: provider.setSearchQuery,
            ),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _buildFilterChip('All Areas', null, provider),
                  ...AppConstants.practiceAreas.map((area) => _buildFilterChip(area, area, provider)),
                ],
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: provider.selectedLanguage,
              decoration: const InputDecoration(
                labelText: 'Filter by Language',
                prefixIcon: Icon(Icons.language),
              ),
              items: [
                const DropdownMenuItem(value: null, child: Text('All Languages')),
                ...AppConstants.languages.map((lang) => DropdownMenuItem(
                      value: lang,
                      child: Text(lang),
                    )),
              ],
              onChanged: provider.setLanguage,
            ),
            const SizedBox(height: 14),
            _buildResultSummary(provider),
            const SizedBox(height: 10),
            _buildChoiceRow<AdvocatesFeeBand>(
              label: 'FEE PER MINUTE',
              values: AdvocatesFeeBand.values,
              selected: provider.feeBand,
              labelOf: (band) => band.label,
              onSelected: provider.setFeeBand,
            ),
            _buildChoiceRow<AdvocatesExperienceBand>(
              label: 'MINIMUM EXPERIENCE',
              values: AdvocatesExperienceBand.values,
              selected: provider.experienceBand,
              labelOf: (band) => band.label,
              onSelected: provider.setExperienceBand,
            ),
            _buildChoiceRow<AdvocatesSort>(
              label: 'SORT BY',
              values: AdvocatesSort.values,
              selected: provider.sort,
              labelOf: (sort) => sort.label,
              onSelected: provider.setSort,
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilterChip(
                  label: const Text('Available now'),
                  selected: provider.availableOnly,
                  onSelected: provider.setAvailableOnly,
                  selectedColor: AppTheme.saffron.withOpacity(0.2),
                  checkmarkColor: AppTheme.saffron,
                ),
                FilterChip(
                  label: const Text('First consultation free'),
                  selected: provider.freeFirstOnly,
                  onSelected: provider.setFreeFirstOnly,
                  selectedColor: AppTheme.saffron.withOpacity(0.2),
                  checkmarkColor: AppTheme.saffron,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              // State the rule rather than leaving the tester to guess why an
              // advocate disappeared: a band only matches a published figure.
              'Fee and experience bands only match advocates who have published '
              'that figure. An advocate who has not is still listed under '
              '"Any", so no profile is dropped by an unstated number.',
              style: TextStyle(fontSize: 11, color: Colors.grey[600], height: 1.4),
            ),
          ],
        ),
      ),
    );
  }

  /// How many profiles the current controls leave, and one action that resets
  /// every control - the old filters and the ones added in review item 1051.
  Widget _buildResultSummary(AdvocatesProvider provider) {
    final matches = provider.filteredAdvocates.length;
    final total = provider.advocates.length;
    final summary = provider.hasNarrowingFilters
        ? '$matches of $total advocates match'
        : '$total advocates listed';

    return Row(
      children: [
        Expanded(
          child: Text(
            summary,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Colors.grey[800],
            ),
          ),
        ),
        if (provider.hasActiveFilters)
          TextButton.icon(
            onPressed: provider.clearFilters,
            icon: const Icon(Icons.filter_alt_off_outlined, size: 16),
            label: const Text('Clear filters'),
            style: TextButton.styleFrom(
              foregroundColor: AppTheme.navy,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              minimumSize: const Size(0, 32),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
      ],
    );
  }

  Widget _buildChoiceRow<T>({
    required String label,
    required List<T> values,
    required T selected,
    required String Function(T value) labelOf,
    required ValueChanged<T> onSelected,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 10,
            letterSpacing: 0.6,
            fontWeight: FontWeight.w700,
            color: Colors.grey[600],
          ),
        ),
        const SizedBox(height: 4),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: values.map((value) {
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(labelOf(value)),
                  selected: value == selected,
                  onSelected: (_) => onSelected(value),
                  selectedColor: AppTheme.saffron.withOpacity(0.2),
                  labelStyle: TextStyle(
                    fontSize: 12,
                    fontWeight: value == selected
                        ? FontWeight.w600
                        : FontWeight.normal,
                  ),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 10),
      ],
    );
  }

  Widget _buildFilterChip(String label, String? value, AdvocatesProvider provider) {
    final isSelected = provider.selectedPracticeArea == value;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: FilterChip(
        label: Text(label),
        selected: isSelected,
        onSelected: (selected) {
          provider.setPracticeArea(selected ? value : null);
        },
        selectedColor: AppTheme.saffron.withOpacity(0.2),
        checkmarkColor: AppTheme.saffron,
      ),
    );
  }

  Widget _buildAdvocatesList(AdvocatesProvider provider) {
    if (provider.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (provider.error != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 48, color: Colors.red),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text('Error: ${provider.error}', textAlign: TextAlign.center),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () => provider.refreshAdvocates(),
              child: const Text('Retry'),
            ),
          ],
        ),
      );
    }

    final advocates = provider.filteredAdvocates;

    if (advocates.isEmpty) {
      return _buildEmptyState(provider);
    }

    return RefreshIndicator(
      // Pulling the list down re-reads the directory, the same way opening it
      // does, so a fee that changed mid-session is never left on screen.
      onRefresh: provider.refreshAdvocates,
      child: ListView.builder(
        padding: const EdgeInsets.only(top: 8, bottom: 16),
        itemCount: advocates.length,
        itemBuilder: (context, index) {
          final advocate = advocates[index];
          return AdvocateCard(
            advocate: advocate,
            onChat: () => context.push('/booking/${advocate.id}?mode=chat&name=${Uri.encodeComponent(advocate.name)}'),
            onCall: () => context.push('/booking/${advocate.id}?mode=call&name=${Uri.encodeComponent(advocate.name)}'),
          );
        },
      ),
    );
  }

  Widget _buildEmptyState(AdvocatesProvider provider) {
    if (provider.advocates.isNotEmpty && provider.hasNarrowingFilters) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.search_off, size: 48, color: Colors.grey),
              const SizedBox(height: 16),
              const Text(
                'No advocates match these filters',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              const Text(
                'A fee or experience band only matches an advocate who published '
                'that figure. Clearing the filters brings the whole directory '
                'back.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey, height: 1.4),
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: provider.clearFilters,
                icon: const Icon(Icons.filter_alt_off_outlined, size: 18),
                label: const Text('Clear filters'),
              ),
            ],
          ),
        ),
      );
    }

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.badge_outlined, size: 56, color: AppTheme.saffron),
            const SizedBox(height: 16),
            const Text(
              'Advocates are being onboarded',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              'Nyaygen is onboarding advocates now. Every application is '
              'checked against the Bar Council enrolment before the profile '
              'is published, so no profile is listed until that check passes.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey, height: 1.4),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: () => context.push('/lawyer-application'),
              icon: const Icon(Icons.assignment_ind_outlined),
              label: const Text('Apply to join as an advocate'),
            ),
          ],
        ),
      ),
    );
  }
}
