import 'package:material_ui/material_ui.dart';

import '../services/firebase_bridge.dart';
import '../services/user_profile_service.dart';
import '../state/toast.dart';
import '../theme/colors.dart';
import '../widgets/common.dart';
import '../widgets/overlays.dart';

/// User Profile Onboarding (mandatory once after Google sign-in) & Settings → Edit Profile.
class UserProfileScreen extends StatefulWidget {
  const UserProfileScreen({
    super.key,
    this.mandatory = false,
    this.initial,
    this.service,
  });

  final bool mandatory;
  final UserProfile? initial;
  final UserProfileService? service;

  @override
  State<UserProfileScreen> createState() => _UserProfileScreenState();
}

class _UserProfileScreenState extends State<UserProfileScreen> {
  late final UserProfileService _svc = widget.service ?? UserProfileService.I;

  late final TextEditingController _name;
  late final TextEditingController _surname;
  late final TextEditingController _mobile;
  late final TextEditingController _age;
  late final TextEditingController _country;
  late final TextEditingController _state;
  late final TextEditingController _district;
  late final TextEditingController _city;

  bool _saving = false;
  bool _fetching = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final p = widget.initial ?? _svc.profile;
    final acctName = FirebaseBridge.I.account?.name.trim() ?? '';
    final parts = acctName.isEmpty ? const <String>[] : acctName.split(RegExp(r'\s+'));
    final firstGuess = parts.isNotEmpty ? parts.first : '';
    final lastGuess = parts.length > 1 ? parts.sublist(1).join(' ') : '';

    _name = TextEditingController(text: p != null && p.name.isNotEmpty ? p.name : firstGuess);
    _surname = TextEditingController(text: p != null && p.surname.isNotEmpty ? p.surname : lastGuess);
    _mobile = TextEditingController(text: p?.mobile ?? '');
    _age = TextEditingController(text: (p != null && p.age > 0) ? '${p.age}' : '');
    _country = TextEditingController(text: p != null && p.country.isNotEmpty ? p.country : 'India');
    _state = TextEditingController(text: p?.state ?? '');
    _district = TextEditingController(text: p?.district ?? '');
    _city = TextEditingController(text: p?.city ?? '');

    if (!widget.mandatory && p == null) {
      _loadExisting();
    }
  }

  Future<void> _loadExisting() async {
    setState(() => _fetching = true);
    final latest = await _svc.fetchLatest();
    if (!mounted) return;
    if (latest != null) {
      if (latest.name.isNotEmpty) _name.text = latest.name;
      if (latest.surname.isNotEmpty) _surname.text = latest.surname;
      if (latest.mobile.isNotEmpty) _mobile.text = latest.mobile;
      if (latest.age > 0) _age.text = '${latest.age}';
      if (latest.country.isNotEmpty) _country.text = latest.country;
      if (latest.state.isNotEmpty) _state.text = latest.state;
      if (latest.district.isNotEmpty) _district.text = latest.district;
      if (latest.city.isNotEmpty) _city.text = latest.city;
    }
    setState(() => _fetching = false);
  }

  @override
  void dispose() {
    _name.dispose();
    _surname.dispose();
    _mobile.dispose();
    _age.dispose();
    _country.dispose();
    _state.dispose();
    _district.dispose();
    _city.dispose();
    super.dispose();
  }

  InputDecoration _dec(String label, String hint) => InputDecoration(
    labelText: label,
    hintText: hint,
    filled: true,
    fillColor: GColors.cream,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: GColors.creamDark),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: GColors.creamDark),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: GColors.maroon, width: 1.5),
    ),
  );

  Future<void> _submit() async {
    if (_saving) return;
    final validation = validateUserProfile(
      name: _name.text,
      surname: _surname.text,
      mobile: _mobile.text,
      ageText: _age.text,
      country: _country.text,
      state: _state.text,
      district: _district.text,
      city: _city.text,
    );
    if (validation != null) {
      setState(() => _error = validation);
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    final next = UserProfile(
      name: _name.text.trim(),
      surname: _surname.text.trim(),
      mobile: _mobile.text.trim(),
      age: int.parse(_age.text.trim()),
      country: _country.text.trim(),
      state: _state.text.trim(),
      district: _district.text.trim(),
      city: _city.text.trim(),
    );

    final err = await _svc.save(next);
    if (!mounted) return;
    setState(() => _saving = false);

    if (err != null) {
      setState(() => _error = err);
      return;
    }

    Toast.show('प्रोफ़ाइल सहेजी गई');
    Navigator.of(context).pop(true);
  }

  Future<void> _signOut() async {
    await FirebaseBridge.I.signOut();
    _svc.resetForSignOut();
    if (!mounted) return;
    Toast.show('लॉगआउट हो गया');
    Navigator.of(context).pop(false);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !widget.mandatory,
      child: Scaffold(
        backgroundColor: GColors.cream,
        appBar: AppBar(
          backgroundColor: GColors.maroon,
          foregroundColor: GColors.cream,
          automaticallyImplyLeading: !widget.mandatory,
          title: Text(
            widget.mandatory ? 'अपनी जानकारी भरें' : 'प्रोफ़ाइल संपादित करें',
            style: GText.sans(size: 18, weight: FontWeight.w700, color: GColors.cream),
          ),
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: FrostCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        widget.mandatory ? 'प्रोफ़ाइल पूरी करें' : 'आपकी प्रोफ़ाइल जानकारी',
                        style: GText.script(size: 20, color: GColors.maroon),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        widget.mandatory
                            ? 'कृपया यह जानकारी एक बार भरें। आगे से लॉगिन करने पर दोबारा नहीं माँगी जाएगी।'
                            : 'यहाँ से आप अपनी जानकारी कभी भी अपडेट कर सकते हैं।',
                        style: GText.sans(size: 13.5, color: GColors.muted, height: 1.45),
                      ),
                      if (_fetching) ...[
                        const SizedBox(height: 12),
                        const LinearProgressIndicator(color: GColors.maroon, backgroundColor: GColors.creamDark),
                      ],
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              key: const ValueKey('profile-name'),
                              controller: _name,
                              textCapitalization: TextCapitalization.words,
                              decoration: _dec('नाम (Name) *', 'जैसे: गौतम'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              key: const ValueKey('profile-surname'),
                              controller: _surname,
                              textCapitalization: TextCapitalization.words,
                              decoration: _dec('उपनाम (Surname) *', 'जैसे: चौबे'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            flex: 2,
                            child: TextField(
                              key: const ValueKey('profile-mobile'),
                              controller: _mobile,
                              keyboardType: TextInputType.phone,
                              decoration: _dec('मोबाइल नंबर (Mobile) *', '10 अंकों का नंबर'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              key: const ValueKey('profile-age'),
                              controller: _age,
                              keyboardType: TextInputType.number,
                              decoration: _dec('आयु (Age) *', '5–120'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        key: const ValueKey('profile-country'),
                        controller: _country,
                        textCapitalization: TextCapitalization.words,
                        decoration: _dec('देश (Country) *', 'India'),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        key: const ValueKey('profile-state'),
                        controller: _state,
                        textCapitalization: TextCapitalization.words,
                        decoration: _dec('राज्य (State) *', 'जैसे: मध्य प्रदेश'),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              key: const ValueKey('profile-district'),
                              controller: _district,
                              textCapitalization: TextCapitalization.words,
                              decoration: _dec('ज़िला (District) *', 'जैसे: भोपाल'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              key: const ValueKey('profile-city'),
                              controller: _city,
                              textCapitalization: TextCapitalization.words,
                              decoration: _dec('शहर / गाँव (City) *', 'शहर या गाँव'),
                            ),
                          ),
                        ],
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          _error!,
                          key: const ValueKey('profile-error'),
                          style: GText.sans(size: 13.5, color: GColors.maroon, weight: FontWeight.w600),
                        ),
                      ],
                      const SizedBox(height: 18),
                      SheetButton(
                        key: const ValueKey('profile-save'),
                        label: _saving ? 'सहेजा जा रहा है…' : 'जानकारी सहेजें',
                        primary: true,
                        enabled: !_saving,
                        onTap: _submit,
                      ),
                      if (widget.mandatory) ...[
                        const SizedBox(height: 10),
                        Center(
                          child: TapTarget(
                            key: const ValueKey('profile-logout'),
                            onTap: _saving ? null : _signOut,
                            child: Padding(
                              padding: const EdgeInsets.all(8),
                              child: Text(
                                'लॉगआउट करें',
                                style: GText.sans(size: 13.5, color: GColors.muted).copyWith(decoration: TextDecoration.underline),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
