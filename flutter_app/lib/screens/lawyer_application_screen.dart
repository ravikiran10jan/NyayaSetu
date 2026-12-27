import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../core/theme.dart';
import '../core/constants.dart';
import '../providers/auth_provider.dart';
import '../widgets/primary_button.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;

class LawyerApplicationScreen extends StatefulWidget {
  const LawyerApplicationScreen({super.key});

  @override
  State<LawyerApplicationScreen> createState() => _LawyerApplicationScreenState();
}

class _LawyerApplicationScreenState extends State<LawyerApplicationScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _enrolmentController = TextEditingController();
  final _otherCityController = TextEditingController();
  final _yearsController = TextEditingController();
  final _chatRateController = TextEditingController();
  final _callRateController = TextEditingController();
  
  String? _selectedBarCouncil;
  String? _selectedState;
  String? _selectedCity;
  List<String> _selectedPracticeAreas = [];
  List<String> _selectedLanguages = [];
  bool _freeFirstConsultation = false;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _enrolmentController.dispose();
    _otherCityController.dispose();
    _yearsController.dispose();
    _chatRateController.dispose();
    _callRateController.dispose();
    super.dispose();
  }

  /// True while the applicant is typing a town that is not in the list for
  /// their state.
  bool get _isOtherCity => _selectedCity == AppConstants.otherCityOption;

  /// The city to submit: the typed town when [otherCityOption] is selected,
  /// otherwise the one chosen from the list.
  String? get _cityValue =>
      _isOtherCity ? _otherCityController.text.trim() : _selectedCity;

  /// Empty means 'no charge declared yet'; anything unparseable is rejected
  /// by the field validator before this runs.
  double _parseRate(String raw) {
    final parsed = double.tryParse(raw.trim());
    return parsed != null && parsed > 0 ? parsed : 0;
  }

  /// Review item 1054: a blank field means "this mode is not priced", so only
  /// a typed figure has to be a valid number. That at least one of the two rates
  /// is above zero cannot be decided field by field - either one satisfies it -
  /// so it is checked across the pair in [_submitApplication].
  String? _validateRate(String? value) {
    final text = (value ?? '').trim();
    if (text.isEmpty) return null;
    final parsed = double.tryParse(text);
    if (parsed == null) return 'Enter a number';
    if (parsed < 0) return 'Cannot be negative';
    return null;
  }

  /// Review item 1054: the backend refuses an application whose chat and call
  /// rates are both zero. Requiring one of them here states the rule before the
  /// applicant submits instead of after a rejected request.
  bool get _hasConsultationRate =>
      _parseRate(_chatRateController.text) > 0 ||
      _parseRate(_callRateController.text) > 0;

  /// Optional, but a declared figure has to be a whole number the backend
  /// accepts (0..60). Blank stays valid and means "not specified".
  String? _validateYears(String? value) {
    final text = (value ?? '').trim();
    if (text.isEmpty) return null;
    final parsed = int.tryParse(text);
    if (parsed == null || parsed < 0 || parsed > 60) {
      return 'Enter years between 0 and 60';
    }
    return null;
  }

  /// Always an int on the wire: the request field is an Integer, and a
  /// string would be rejected. Blank or out-of-range means 0 = not stated.
  int _parseYears(String raw) {
    final parsed = int.tryParse(raw.trim());
    if (parsed == null || parsed < 0 || parsed > 60) return 0;
    return parsed;
  }

  /// Backend errors carry a {success, message} envelope. A 400 from this
  /// endpoint now says exactly what the application is missing - "at least one
  /// consultation rate is required", for instance - so that sentence is shown
  /// verbatim instead of a generic "Failed to submit application" (1054).
  String _errorText(http.Response response, String fallback) {
    try {
      final decoded = json.decode(response.body);
      if (decoded is Map<String, dynamic>) {
        final message = decoded['message'];
        if (message is String && message.trim().isNotEmpty) {
          return message.trim();
        }
      }
    } catch (_) {
      // Non-JSON body (an HTML error page): fall through to the fallback.
    }
    return '$fallback (HTTP ${response.statusCode})';
  }

  /// A thrown client-side exception carries developer text. Strip the wrapper
  /// and name the one case worth knowing, so the snackbar reads as a sentence.
  String _friendlyError(Object error) {
    if (error is http.ClientException) {
      return 'Could not reach the server. Check your connection and try again.';
    }
    final text = error.toString().replaceFirst('Exception: ', '').trim();
    return text.isEmpty ? 'Could not submit your application.' : text;
  }

  Future<void> _submitApplication() async {
    if (!_formKey.currentState!.validate()) return;
    
    if (_selectedState == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a jurisdiction state')),
      );
      return;
    }
    
    if (_selectedPracticeAreas.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select at least one practice area')),
      );
      return;
    }
    
    if (_selectedLanguages.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select at least one language')),
      );
      return;
    }

    // Review item 1054: named explicitly, because a blank pair used to read as
    // "optional" and the server only said so after submission.
    if (!_hasConsultationRate) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Set a per-minute charge for chat or call: at least one of the two '
            'rates must be above zero.',
          ),
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      final response = await http.post(
        Uri.parse('${AppConstants.apiBaseUrl}/lawyer-applications'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'name': _nameController.text,
          'email': _emailController.text,
          'barCouncil': _selectedBarCouncil,
          'enrolmentNumber': _enrolmentController.text,
          'jurisdictionState': _selectedState,
          'city': _cityValue,
          'practiceAreas': _selectedPracticeAreas,
          'languages': _selectedLanguages,
          'yearsOfExperience': _parseYears(_yearsController.text),
          'chatRatePerMinute': _parseRate(_chatRateController.text),
          'callRatePerMinute': _parseRate(_callRateController.text),
          'freeFirstConsultation': _freeFirstConsultation,
        }),
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        if (!mounted) return;
        // Review item 1056: the new application is not part of the profile, so
        // the app is told about it before the status screen opens; otherwise
        // that screen believes this account has never applied.
        await context.read<AuthProvider>().refreshApplicationStatus();
        if (!mounted) return;
        final messenger = ScaffoldMessenger.of(context);
        // Review item 1053: this form is a top-level route, reached by `go` from
        // registration and from role selection, so `Navigator.pop` left an empty
        // navigator and the person stared at a blank screen. `go` replaces the
        // form with a real screen whichever way it was opened, and the app-level
        // messenger keeps the confirmation visible across that change.
        context.go('/my-application');
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Application submitted. Its review status is below.'),
            backgroundColor: AppTheme.green,
          ),
        );
        return;
      }

      // Review item 1054: a 400 from this endpoint now explains what is wrong,
      // so the server's own sentence reaches the applicant.
      final message = _errorText(response, 'Could not submit your application');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_friendlyError(e))),
      );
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
        title: const Text('Lawyer Application'),
        backgroundColor: AppTheme.saffron,
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 20),
              const Icon(
                Icons.gavel,
                size: 64,
                color: AppTheme.navy,
              ),
              const SizedBox(height: 16),
              const Text(
                'Join as an Advocate',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'Fill in your details to apply as a verified advocate on Nyaygen',
                style: TextStyle(color: Colors.grey[600]),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 32),
              TextFormField(
                controller: _nameController,
                decoration: const InputDecoration(
                  labelText: 'Full Name',
                  prefixIcon: Icon(Icons.person),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Please enter your name';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Email',
                  prefixIcon: Icon(Icons.email),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Please enter your email';
                  }
                  if (!value.contains('@')) {
                    return 'Please enter a valid email';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                value: _selectedBarCouncil,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Bar Council',
                  prefixIcon: Icon(Icons.business),
                  // The longer council names need the full row width.
                  helperText: 'The State Bar Council you are enrolled with',
                ),
                items: AppConstants.barCouncils.map((council) {
                  return DropdownMenuItem(
                    value: council,
                    child: Text(council, overflow: TextOverflow.ellipsis),
                  );
                }).toList(),
                onChanged: (value) {
                  setState(() => _selectedBarCouncil = value);
                },
                validator: (value) {
                  if (value == null) {
                    return 'Please select your bar council';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _enrolmentController,
                decoration: const InputDecoration(
                  labelText: 'Enrolment Number',
                  prefixIcon: Icon(Icons.badge),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Please enter your enrolment number';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              // Digits only, so the field cannot hold text the backend would
              // reject as a non-integer.
              TextFormField(
                controller: _yearsController,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: 'Years of experience',
                  prefixIcon: Icon(Icons.timeline),
                  // Short enough to fit on one line: the longer wording was
                  // ellipsised mid-quote on a phone, which read as a broken
                  // field on the very form an advocate has to fill in.
                  helperText: 'Whole years at the bar. Optional.',
                ),
                validator: _validateYears,
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                value: _selectedState,
                decoration: const InputDecoration(
                  labelText: 'Jurisdiction State',
                  prefixIcon: Icon(Icons.location_on),
                ),
                items: AppConstants.indianStates.map((state) {
                  return DropdownMenuItem(value: state, child: Text(state));
                }).toList(),
                onChanged: (value) {
                  setState(() {
                    _selectedState = value;
                    // Cities are keyed by state, so a previously chosen city
                    // cannot carry over to a different jurisdiction.
                    _selectedCity = null;
                    _otherCityController.clear();
                  });
                },
                validator: (value) {
                  if (value == null) {
                    return 'Please select a state';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              // Populated from the chosen state, so it stays disabled until then.
              DropdownButtonFormField<String>(
                value: _selectedCity,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: 'City',
                  prefixIcon: const Icon(Icons.location_city),
                  hintText: _selectedState == null
                      ? 'Choose a jurisdiction state first'
                      : 'Select your city',
                ),
                items: AppConstants.citiesFor(_selectedState).map((city) {
                  return DropdownMenuItem(
                    value: city,
                    child: Text(city, overflow: TextOverflow.ellipsis),
                  );
                }).toList(),
                onChanged: _selectedState == null
                    ? null
                    : (value) {
                        setState(() => _selectedCity = value);
                      },
                validator: (value) {
                  if (value == null) {
                    return 'Please select your city';
                  }
                  return null;
                },
              ),
              // Only shown for towns missing from the list, so that no
              // applicant is blocked by the districts we cover.
              if (_isOtherCity) ...[
                const SizedBox(height: 16),
                TextFormField(
                  controller: _otherCityController,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                    labelText: 'City or town name',
                    prefixIcon: const Icon(Icons.edit_location_alt),
                    helperText: 'Not listed under $_selectedState',
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Please enter your city';
                    }
                    return null;
                  },
                ),
              ],
              const SizedBox(height: 24),
              const Text(
                'Practice Areas',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: AppConstants.practiceAreas.map((area) {
                  final isSelected = _selectedPracticeAreas.contains(area);
                  return FilterChip(
                    label: Text(area),
                    selected: isSelected,
                    onSelected: (selected) {
                      setState(() {
                        if (selected) {
                          _selectedPracticeAreas.add(area);
                        } else {
                          _selectedPracticeAreas.remove(area);
                        }
                      });
                    },
                    selectedColor: AppTheme.saffron.withOpacity(0.2),
                    checkmarkColor: AppTheme.saffron,
                  );
                }).toList(),
              ),
              const SizedBox(height: 24),
              const Text(
                'Languages',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: AppConstants.languages.map((language) {
                  final isSelected = _selectedLanguages.contains(language);
                  return FilterChip(
                    label: Text(language),
                    selected: isSelected,
                    onSelected: (selected) {
                      setState(() {
                        if (selected) {
                          _selectedLanguages.add(language);
                        } else {
                          _selectedLanguages.remove(language);
                        }
                      });
                    },
                    selectedColor: AppTheme.saffron.withOpacity(0.2),
                    checkmarkColor: AppTheme.saffron,
                  );
                }).toList(),
              ),
              const SizedBox(height: 24),
              const Text(
                'Consultation charges',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Text(
                'Set your own per-minute charges. At least one of the two is '
                'required: an application whose chat and call rates are both zero '
                'is refused. Leave a mode at 0 if you do not offer it, and a free '
                'first consultation can be offered on top. ₹10-₹25 per minute is'
                ' the range most advocates in this directory currently quote.',
                style: TextStyle(color: Colors.grey[700], fontSize: 13, height: 1.4),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _chatRateController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Chat ₹/min',
                        prefixIcon: Icon(Icons.chat_outlined),
                      ),
                      validator: _validateRate,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _callRateController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Call ₹/min',
                        prefixIcon: Icon(Icons.call_outlined),
                      ),
                      validator: _validateRate,
                    ),
                  ),
                ],
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Offer a free first consultation'),
                subtitle: const Text('Shown to clients on your profile'),
                value: _freeFirstConsultation,
                activeColor: AppTheme.saffron,
                onChanged: (value) {
                  setState(() => _freeFirstConsultation = value);
                },
              ),
              const SizedBox(height: 24),
              PrimaryButton(
                text: 'Submit Application',
                isLoading: _isSubmitting,
                onPressed: _submitApplication,
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}
