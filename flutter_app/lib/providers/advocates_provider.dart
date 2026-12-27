import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/advocate.dart';

/// Fee bands offered by the directory (review item 1051).
///
/// A band only matches an advocate who has stated a per-minute charge. Zero is
/// the model's "not specified" (see `Advocate.hasRates`), so it is never read as
/// "cheap": those advocates stay visible under [any].
enum AdvocatesFeeBand {
  any('Any fee'),
  upto10('Upto ₹10/min'),
  from11to25('₹11-25/min'),
  from26('₹26+/min');

  const AdvocatesFeeBand(this.label);

  final String label;
}

/// Minimum-experience bands (review item 1051).
///
/// Same rule as the fee band: an advocate who never stated their years cannot
/// satisfy a band, because 0 means "not specified" rather than "no experience"
/// (defect 1040). The directory states that in the UI next to the count.
enum AdvocatesExperienceBand {
  any('Any experience', 0),
  onePlus('1+ yrs', 1),
  fivePlus('5+ yrs', 5),
  tenPlus('10+ yrs', 10);

  const AdvocatesExperienceBand(this.label, this.minimumYears);

  final String label;
  final int minimumYears;
}

/// The order the client asked the directory to be shown in.
enum AdvocatesSort {
  recommended('Recommended'),
  lowestFee('Lowest fee'),
  highestExperience('Highest experience'),
  rating('Rating');

  const AdvocatesSort(this.label);

  final String label;
}

/// The lowest per-minute charge an advocate has actually published, or 0 when
/// they published none. The one place the "0 means unstated" rule is applied to
/// charges for filtering and sorting.
double statedLowestRate(Advocate advocate) {
  final rates = <double>[
    advocate.chatRatePerMinute,
    advocate.callRatePerMinute,
  ].where((rate) => rate > 0).toList();
  if (rates.isEmpty) return 0;
  rates.sort();
  return rates.first;
}

class AdvocatesProvider with ChangeNotifier {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  List<Advocate> _advocates = [];
  bool _isLoading = false;
  String? _error;
  String? _selectedPracticeArea;
  String? _selectedLanguage;
  String _searchQuery = '';
  AdvocatesFeeBand _feeBand = AdvocatesFeeBand.any;
  AdvocatesExperienceBand _experienceBand = AdvocatesExperienceBand.any;
  bool _availableOnly = false;
  bool _freeFirstOnly = false;
  AdvocatesSort _sort = AdvocatesSort.recommended;

  /// A directory read already on the wire. The booking screen and the directory
  /// can open together, and two concurrent reads used to race each other's
  /// loading flag.
  Future<void>? _inFlight;

  List<Advocate> get advocates => _advocates;
  bool get isLoading => _isLoading;
  String? get error => _error;
  String? get selectedPracticeArea => _selectedPracticeArea;
  String? get selectedLanguage => _selectedLanguage;
  String get searchQuery => _searchQuery;
  AdvocatesFeeBand get feeBand => _feeBand;
  AdvocatesExperienceBand get experienceBand => _experienceBand;
  bool get availableOnly => _availableOnly;
  bool get freeFirstOnly => _freeFirstOnly;
  AdvocatesSort get sort => _sort;

  /// True when anything would narrow or reorder the directory, so the screen
  /// knows whether a "Clear filters" action is worth offering.
  bool get hasActiveFilters =>
      _searchQuery.isNotEmpty ||
      (_selectedPracticeArea ?? '').isNotEmpty ||
      (_selectedLanguage ?? '').isNotEmpty ||
      _feeBand != AdvocatesFeeBand.any ||
      _experienceBand != AdvocatesExperienceBand.any ||
      _availableOnly ||
      _freeFirstOnly ||
      _sort != AdvocatesSort.recommended;

  /// True when a narrowing filter (not merely a sort) is applied. Used for the
  /// wording of an empty list: "nothing matches these filters" only makes sense
  /// when a filter is narrowing the directory.
  bool get hasNarrowingFilters =>
      _searchQuery.isNotEmpty ||
      (_selectedPracticeArea ?? '').isNotEmpty ||
      (_selectedLanguage ?? '').isNotEmpty ||
      _feeBand != AdvocatesFeeBand.any ||
      _experienceBand != AdvocatesExperienceBand.any ||
      _availableOnly ||
      _freeFirstOnly;

  List<Advocate> get filteredAdvocates {
    List<Advocate> filtered = _advocates;

    if (_searchQuery.isNotEmpty) {
      filtered = filtered.where((advocate) {
        return advocate.name.toLowerCase().contains(_searchQuery.toLowerCase()) ||
               advocate.practiceArea.toLowerCase().contains(_searchQuery.toLowerCase());
      }).toList();
    }

    if (_selectedPracticeArea != null && _selectedPracticeArea!.isNotEmpty) {
      // Advocates can list several areas, so test membership: equality
      // hid every advocate whose area string was a joined list.
      filtered = filtered
          .where((a) =>
              a.practiceAreas.contains(_selectedPracticeArea) ||
              a.practiceArea == _selectedPracticeArea)
          .toList();
    }

    if (_selectedLanguage != null && _selectedLanguage!.isNotEmpty) {
      filtered = filtered.where((a) => a.languages.contains(_selectedLanguage)).toList();
    }

    // Review item 1051: the new bands. Both use the model's "0 means not
    // specified" rule, so an advocate who published no figure is left out of a
    // band the client chose knowingly rather than being mistaken for a cheap or
    // junior advocate.
    if (_feeBand != AdvocatesFeeBand.any) {
      filtered = filtered.where((a) => _matchesFeeBand(a, _feeBand)).toList();
    }

    if (_experienceBand != AdvocatesExperienceBand.any) {
      final minimum = _experienceBand.minimumYears;
      filtered = filtered
          .where((a) => a.hasExperience && a.yearsOfExperience >= minimum)
          .toList();
    }

    if (_availableOnly) {
      filtered = filtered.where((a) => a.isAvailable).toList();
    }

    if (_freeFirstOnly) {
      filtered = filtered.where((a) => a.freeFirstConsultation).toList();
    }

    return _applySort(filtered);
  }

  bool _matchesFeeBand(Advocate advocate, AdvocatesFeeBand band) {
    final rate = statedLowestRate(advocate);
    if (rate <= 0) return false;
    switch (band) {
      case AdvocatesFeeBand.any:
        return true;
      case AdvocatesFeeBand.upto10:
        return rate <= 10;
      case AdvocatesFeeBand.from11to25:
        return rate > 10 && rate <= 25;
      case AdvocatesFeeBand.from26:
        return rate > 25;
    }
  }

  /// Sorts a copy, keeping the directory's own order for equal values so the
  /// list does not shuffle between rebuilds.
  List<Advocate> _applySort(List<Advocate> advocates) {
    if (_sort == AdvocatesSort.recommended || advocates.length < 2) {
      return advocates;
    }
    final indexed = advocates.asMap().entries.toList();
    indexed.sort((a, b) {
      final comparison = _compare(a.value, b.value);
      return comparison != 0 ? comparison : a.key.compareTo(b.key);
    });
    return indexed.map((entry) => entry.value).toList();
  }

  int _compare(Advocate a, Advocate b) {
    switch (_sort) {
      case AdvocatesSort.lowestFee:
        final rateA = statedLowestRate(a);
        final rateB = statedLowestRate(b);
        // Advocates who published no charge sort last: they cannot be claimed
        // to be cheap, and they cannot be claimed to be pricey either.
        if (rateA == rateB) return 0;
        if (rateA <= 0) return 1;
        if (rateB <= 0) return -1;
        return rateA.compareTo(rateB);
      case AdvocatesSort.highestExperience:
        if (a.hasExperience == b.hasExperience) {
          return b.yearsOfExperience.compareTo(a.yearsOfExperience);
        }
        // Unstated experience sorts last rather than as zero years.
        return a.hasExperience ? -1 : 1;
      case AdvocatesSort.rating:
        return b.rating.compareTo(a.rating);
      case AdvocatesSort.recommended:
        return 0;
    }
  }

  Future<void> loadAdvocates() => _readDirectory();

  /// Re-reads the directory from the server.
  ///
  /// Review item 1051: the directory is the only place the app caches an
  /// advocate's advertised charges and free-first offer, so a screen that shows
  /// a price asks for this rather than trusting whatever list is in memory.
  Future<void> refreshAdvocates() => _readDirectory();

  Future<void> _readDirectory() {
    final inFlight = _inFlight;
    if (inFlight != null) return inFlight;
    final future = _fetchDirectory();
    _inFlight = future;
    future.then<void>(
      (_) => _clearInFlight(future),
      onError: (Object _) => _clearInFlight(future),
    );
    return future;
  }

  void _clearInFlight(Future<void> future) {
    if (identical(_inFlight, future)) _inFlight = null;
  }

  Future<void> _fetchDirectory() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final snapshot = await _firestore
          .collection('lawyers')
          .where('status', isEqualTo: 'active')
          .get();

      _advocates = snapshot.docs
          .map((doc) => Advocate.fromJson({
                ...doc.data(),
                'id': doc.id,
              }))
          .toList();
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void setPracticeArea(String? area) {
    _selectedPracticeArea = area;
    notifyListeners();
  }

  void setLanguage(String? language) {
    _selectedLanguage = language;
    notifyListeners();
  }

  void setSearchQuery(String query) {
    _searchQuery = query;
    notifyListeners();
  }

  void setFeeBand(AdvocatesFeeBand band) {
    _feeBand = band;
    notifyListeners();
  }

  void setExperienceBand(AdvocatesExperienceBand band) {
    _experienceBand = band;
    notifyListeners();
  }

  void setAvailableOnly(bool value) {
    _availableOnly = value;
    notifyListeners();
  }

  void setFreeFirstOnly(bool value) {
    _freeFirstOnly = value;
    notifyListeners();
  }

  void setSort(AdvocatesSort sort) {
    _sort = sort;
    notifyListeners();
  }

  /// Resets every control the directory offers, including the fee, experience,
  /// availability, free-first and sort controls added in review item 1051 - not
  /// just the search, area and language filters.
  void clearFilters() {
    _searchQuery = '';
    _selectedPracticeArea = null;
    _selectedLanguage = null;
    _feeBand = AdvocatesFeeBand.any;
    _experienceBand = AdvocatesExperienceBand.any;
    _availableOnly = false;
    _freeFirstOnly = false;
    _sort = AdvocatesSort.recommended;
    notifyListeners();
  }
}
