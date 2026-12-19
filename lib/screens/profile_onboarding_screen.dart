import 'package:material_ui/material_ui.dart';

import '../data/india_locations.dart';
import '../services/firebase_bridge.dart';
import '../services/user_profile_service.dart';
import '../state/toast.dart';
import '../theme/colors.dart';
import '../widgets/common.dart';

/// User Profile Onboarding (mandatory once after Google sign-in) & Settings → Edit Profile.
///
/// t728u redesign: hero header, three grouped cards, Age slider (5–100, −/+),
/// Country picker and searchable State / City-District pickers for India.
/// Still sends the same 8 fields to POST /user/profile:
/// name, surname, mobile, age, country, state, district, city.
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

class _Palette {
  const _Palette(this.dark, this.primary);
  final bool dark;
  final Color primary;

  factory _Palette.of(BuildContext context) {
    final t = Theme.of(context);
    final dark = t.brightness == Brightness.dark;
    return _Palette(dark, dark ? GColors.goldLight : t.colorScheme.primary);
  }

  Color get bg => dark ? const Color(0xFF16100C) : const Color(0xFFFFF8EE);
  Color get card => dark ? const Color(0xFF231A14) : Colors.white;
  Color get field => dark ? const Color(0xFF2C211A) : const Color(0xFFFFFBF4);
  Color get border => dark ? const Color(0xFF43342A) : const Color(0xFFF0DFC0);
  Color get text => dark ? const Color(0xFFF6EBDD) : GColors.text;
  Color get muted => dark ? const Color(0xFFBFA68C) : GColors.muted;
  Color get soft => dark ? const Color(0xFF3A2A1E) : const Color(0xFFFCEEDF);
  Color get accent => dark ? GColors.goldLight : GColors.saffronDark;
}

class _UserProfileScreenState extends State<UserProfileScreen> {
  late final UserProfileService _svc = widget.service ?? UserProfileService.I;

  late final TextEditingController _name;
  late final TextEditingController _surname;
  late final TextEditingController _mobile;
  late final TextEditingController _district;
  late final TextEditingController _city;
  late final TextEditingController _stateOther;
  late final TextEditingController _countryOther;

  int _age = 25;
  String _country = 'India';
  String _state = '';
  bool _cityOther = false; // user chose "अन्य" for city → type district + city
  bool _stateOtherMode = false;

  bool _saving = false;
  bool _fetching = false;
  String? _error;

  bool get _india => isIndiaCountry(_country);
  bool get _countryListed => kCountries.any(
    (c) =>
        c.en.toLowerCase() == _country.trim().toLowerCase() && c.en != 'Other',
  );

  @override
  void initState() {
    super.initState();
    final p = widget.initial ?? _svc.profile;
    final acctName = FirebaseBridge.I.account?.name.trim() ?? '';
    final parts = acctName.isEmpty
        ? const <String>[]
        : acctName.split(RegExp(r'\s+'));
    final firstGuess = parts.isNotEmpty ? parts.first : '';
    final lastGuess = parts.length > 1 ? parts.sublist(1).join(' ') : '';

    _name = TextEditingController(
      text: p != null && p.name.isNotEmpty ? p.name : firstGuess,
    );
    _surname = TextEditingController(
      text: p != null && p.surname.isNotEmpty ? p.surname : lastGuess,
    );
    _mobile = TextEditingController(text: p?.mobile ?? '');
    _district = TextEditingController();
    _city = TextEditingController();
    _stateOther = TextEditingController();
    _countryOther = TextEditingController();
    _applyPlace(p);

    if (!widget.mandatory && p == null) {
      _loadExisting();
    }
  }

  void _applyPlace(UserProfile? p) {
    if (p != null && p.age > 0) _age = p.age.clamp(5, 120);
    _country = p != null && p.country.isNotEmpty ? p.country : 'India';
    _state = p?.state ?? '';
    _district.text = p?.district ?? '';
    _city.text = p?.city ?? '';
    _countryOther.text = (!_india && !_countryListed) ? _country : '';
    final st = findIndiaState(_state);
    _stateOtherMode = _india && _state.isNotEmpty && st == null;
    _stateOther.text = _stateOtherMode ? _state : (!_india ? _state : '');
    // Saved city / district not in the state's list → keep them visible in the typed fallback.
    _cityOther = false;
    if (_india && st != null) {
      bool inList(String v) => st.places.any(
        (c) => c.en.toLowerCase() == v.trim().toLowerCase() || c.hi == v.trim(),
      );
      final city = _city.text.trim();
      final dist = _district.text.trim();
      if (city.isNotEmpty && !inList(city)) _cityOther = true;
      if (dist.isNotEmpty && !inList(dist)) _cityOther = true;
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
      _applyPlace(latest);
    }
    setState(() => _fetching = false);
  }

  @override
  void dispose() {
    _name.dispose();
    _surname.dispose();
    _mobile.dispose();
    _district.dispose();
    _city.dispose();
    _stateOther.dispose();
    _countryOther.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------- pickers

  Future<void> _pickCountry() async {
    final picked = await _showPicker(
      context,
      title: 'देश चुनें',
      items: kCountries,
      selected: _country,
    );
    if (picked == null) return;
    setState(() {
      final wasIndia = _india;
      if (picked.en == 'Other') {
        _country = 'Other';
        _countryOther.clear();
      } else {
        _country = picked.en;
      }
      if (wasIndia != _india) {
        _state = '';
        _stateOther.clear();
        _stateOtherMode = false;
        _cityOther = false;
        _district.clear();
        _city.clear();
      }
      _error = null;
    });
  }

  Future<void> _pickState() async {
    final picked = await _showPicker(
      context,
      title: 'राज्य / केंद्र शासित प्रदेश चुनें',
      items: [for (final s in kIndiaStates) IndiaPlace(s.en, s.hi)],
      selected: _state,
      allowOther: true,
      badges: {
        for (final s in kIndiaStates)
          if (s.unionTerritory) s.en: 'UT',
      },
    );
    if (picked == null) return;
    setState(() {
      _error = null;
      if (picked.en == kOtherPlace) {
        _stateOtherMode = true;
        _stateOther.clear();
        _state = '';
        _cityOther = true;
        _city.clear();
        _district.clear();
        return;
      }
      final changed = picked.en != _state;
      _stateOtherMode = false;
      _state = picked.en;
      if (changed) {
        _cityOther = false;
        _district.clear();
        _city.clear();
      }
    });
  }

  Future<void> _pickCity() async {
    final st = findIndiaState(_state);
    if (st == null) {
      setState(() => _error = 'पहले राज्य चुनें');
      return;
    }
    final picked = await _showPicker(
      context,
      title: '${st.hi} — शहर / ज़िला चुनें',
      items: st.places,
      selected: _city.text,
      allowOther: true,
    );
    if (picked == null) return;
    setState(() {
      _error = null;
      if (picked.en == kOtherPlace) {
        _cityOther = true;
        _city.clear();
        _district.clear();
        return;
      }
      _cityOther = false;
      _city.text = picked.en;
      _district.text = picked.en;
    });
  }

  // ---------------------------------------------------------------- submit

  Future<void> _submit() async {
    if (_saving) return;
    var country = _country.trim();
    if (!_india && !_countryListed) country = _countryOther.text.trim();
    final state =
        (_india
                ? (_stateOtherMode ? _stateOther.text : _state)
                : (_stateOther.text.isNotEmpty ? _stateOther.text : _state))
            .trim();
    var city = _city.text.trim();
    var district = _district.text.trim();
    if (_india && !_cityOther && !_stateOtherMode) district = city;
    if (district.isEmpty) district = city;
    if (city.isEmpty) city = district;

    final validation = validateUserProfile(
      name: _name.text,
      surname: _surname.text,
      mobile: _mobile.text,
      ageText: '$_age',
      country: country,
      state: state,
      district: district,
      city: city,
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
      age: _age,
      country: country,
      state: state,
      district: district,
      city: city,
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

  // ---------------------------------------------------------------- UI

  @override
  Widget build(BuildContext context) {
    final p = _Palette.of(context);
    return PopScope(
      canPop: !widget.mandatory,
      child: Scaffold(
        backgroundColor: p.bg,
        appBar: AppBar(
          backgroundColor: GColors.maroon,
          foregroundColor: Colors.white,
          elevation: 0,
          automaticallyImplyLeading: !widget.mandatory,
          title: Text(
            widget.mandatory ? 'अपनी जानकारी भरें' : 'प्रोफ़ाइल संपादित करें',
            style: GText.sans(
              size: 18,
              weight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _hero(p),
                    if (_fetching) ...[
                      const SizedBox(height: 10),
                      const LinearProgressIndicator(
                        color: GColors.maroon,
                        backgroundColor: GColors.creamDark,
                      ),
                    ],
                    const SizedBox(height: 14),
                    _personalCard(p),
                    const SizedBox(height: 14),
                    _ageCard(p),
                    const SizedBox(height: 14),
                    _placeCard(p),
                    if (_error != null) ...[
                      const SizedBox(height: 14),
                      Container(
                        key: const ValueKey('profile-error'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: GColors.pillMaroon,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: GColors.maroonLight.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.error_outline,
                              color: GColors.maroon,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _error!,
                                style: GText.sans(
                                  size: 13.5,
                                  color: GColors.maroon,
                                  weight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    _submitButton(),
                    if (widget.mandatory) ...[
                      const SizedBox(height: 8),
                      Center(
                        child: TapTarget(
                          key: const ValueKey('profile-logout'),
                          onTap: _saving ? null : _signOut,
                          child: Padding(
                            padding: const EdgeInsets.all(8),
                            child: Text(
                              'लॉगआउट करें',
                              style: GText.sans(
                                size: 13.5,
                                color: p.muted,
                              ).copyWith(decoration: TextDecoration.underline),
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
    );
  }

  Widget _hero(_Palette p) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: p.dark
              ? const [Color(0xFF5A1622), Color(0xFF8A3A12)]
              : const [GColors.maroon, Color(0xFF9E2E2A), GColors.saffron],
        ),
        boxShadow: [
          BoxShadow(
            color: GColors.maroon.withValues(alpha: 0.22),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withValues(alpha: 0.16),
              border: Border.all(
                color: GColors.goldLight.withValues(alpha: 0.8),
                width: 1.5,
              ),
            ),
            child: const Icon(
              Icons.person_pin_rounded,
              color: Colors.white,
              size: 32,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.mandatory ? 'आपका स्वागत है' : 'आपकी प्रोफ़ाइल',
                  style: GText.sans(
                    size: 19,
                    weight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  widget.mandatory
                      ? 'बस एक बार जानकारी भरें — आगे से दोबारा नहीं पूछी जाएगी।'
                      : 'अपनी जानकारी कभी भी अपडेट करें।',
                  style: GText.sans(
                    size: 13,
                    color: Colors.white.withValues(alpha: 0.92),
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _card(
    _Palette p, {
    required IconData icon,
    required String title,
    String? hint,
    required List<Widget> children,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: p.border),
        boxShadow: [
          BoxShadow(
            color: GColors.brown.withValues(alpha: p.dark ? 0.25 : 0.06),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: p.soft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 19, color: p.primary),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: GText.sans(
                    size: 16,
                    weight: FontWeight.w700,
                    color: p.text,
                  ),
                ),
              ),
              if (hint != null)
                Text(hint, style: GText.sans(size: 12, color: p.muted)),
            ],
          ),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }

  InputDecoration _dec(
    _Palette p,
    String label,
    String hint, {
    Widget? prefix,
    IconData? icon,
  }) => InputDecoration(
    labelText: label,
    hintText: hint,
    prefixIcon:
        prefix ?? (icon == null ? null : Icon(icon, size: 20, color: p.muted)),
    labelStyle: GText.sans(size: 14, color: p.muted),
    hintStyle: GText.sans(size: 14, color: p.muted.withValues(alpha: 0.7)),
    floatingLabelStyle: GText.sans(
      size: 14,
      color: p.primary,
      weight: FontWeight.w600,
    ),
    filled: true,
    fillColor: p.field,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: p.border),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: p.border),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: p.primary, width: 1.6),
    ),
  );

  Widget _personalCard(_Palette p) {
    final style = GText.sans(
      size: 15.5,
      color: p.text,
      weight: FontWeight.w500,
    );
    return _card(
      p,
      icon: Icons.badge_outlined,
      title: 'व्यक्तिगत जानकारी',
      hint: '* ज़रूरी',
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextField(
                key: const ValueKey('profile-name'),
                controller: _name,
                style: style,
                textCapitalization: TextCapitalization.words,
                decoration: _dec(p, 'नाम *', 'गौतम'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                key: const ValueKey('profile-surname'),
                controller: _surname,
                style: style,
                textCapitalization: TextCapitalization.words,
                decoration: _dec(p, 'उपनाम *', 'चौबे'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('profile-mobile'),
          controller: _mobile,
          style: style,
          keyboardType: TextInputType.phone,
          decoration: _dec(
            p,
            'मोबाइल नंबर *',
            '10 अंकों का नंबर',
            prefix: _india
                ? Padding(
                    padding: const EdgeInsets.only(left: 12, right: 8),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '+91',
                          style: GText.sans(
                            size: 15,
                            color: p.text,
                            weight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(width: 1, height: 22, color: p.border),
                      ],
                    ),
                  )
                : Icon(Icons.phone_outlined, size: 20, color: p.muted),
          ),
        ),
      ],
    );
  }

  int get _ageMax => _age > 100 ? 120 : 100;
  void _setAge(int v) => setState(() => _age = v.clamp(5, _ageMax));

  Widget _ageCard(_Palette p) {
    return _card(
      p,
      icon: Icons.cake_outlined,
      title: 'उम्र',
      children: [
        Center(
          child: Container(
            key: const ValueKey('profile-age-badge'),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [GColors.maroon, GColors.maroonLight],
              ),
              borderRadius: BorderRadius.circular(999),
              boxShadow: [
                BoxShadow(
                  color: GColors.maroon.withValues(alpha: 0.25),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  '$_age',
                  style: GText.sans(
                    size: 18,
                    weight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  'वर्ष',
                  style: GText.sans(
                    size: 13,
                    weight: FontWeight.w600,
                    color: GColors.goldLight,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            _stepBtn(
              p,
              Icons.remove_rounded,
              'profile-age-minus',
              _age > 5 ? () => _setAge(_age - 1) : null,
            ),
            Expanded(
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 8,
                  activeTrackColor: GColors.saffron,
                  inactiveTrackColor: p.dark
                      ? const Color(0xFF43342A)
                      : GColors.meterTrack,
                  thumbColor: GColors.maroon,
                  overlayColor: GColors.saffron.withValues(alpha: 0.18),
                  thumbShape: const RoundSliderThumbShape(
                    enabledThumbRadius: 13,
                    elevation: 3,
                  ),
                  activeTickMarkColor: Colors.transparent,
                  inactiveTickMarkColor: Colors.transparent,
                ),
                child: Slider(
                  key: const ValueKey('profile-age'),
                  min: 5,
                  max: _ageMax.toDouble(),
                  divisions: _ageMax - 5,
                  value: _age.toDouble().clamp(5, _ageMax.toDouble()),
                  label: '$_age वर्ष',
                  onChanged: (v) => _setAge(v.round()),
                ),
              ),
            ),
            _stepBtn(
              p,
              Icons.add_rounded,
              'profile-age-plus',
              _age < _ageMax ? () => _setAge(_age + 1) : null,
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 52),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('5', style: GText.sans(size: 12, color: p.muted)),
              Text('$_ageMax', style: GText.sans(size: 12, color: p.muted)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _stepBtn(_Palette p, IconData icon, String key, VoidCallback? onTap) {
    return Material(
      color: onTap == null ? p.border.withValues(alpha: 0.5) : p.soft,
      shape: CircleBorder(side: BorderSide(color: p.border)),
      child: InkWell(
        key: ValueKey(key),
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 42,
          height: 42,
          child: Icon(
            icon,
            color: onTap == null ? p.muted : p.primary,
            size: 24,
          ),
        ),
      ),
    );
  }

  Widget _placeCard(_Palette p) {
    final style = GText.sans(
      size: 15.5,
      color: p.text,
      weight: FontWeight.w500,
    );
    final st = findIndiaState(_state);
    final children = <Widget>[
      _pickerTile(
        p,
        key: 'profile-country',
        icon: Icons.public_rounded,
        label: 'देश *',
        value: _country == 'Other' ? 'अन्य (Other)' : _countryLabel(_country),
        placeholder: 'देश चुनें',
        onTap: _pickCountry,
      ),
    ];
    if (!_india && !_countryListed) {
      children.addAll([
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('profile-country-other'),
          controller: _countryOther,
          style: style,
          textCapitalization: TextCapitalization.words,
          decoration: _dec(
            p,
            'देश का नाम *',
            'देश लिखें',
            icon: Icons.edit_outlined,
          ),
        ),
      ]);
    }
    children.add(const SizedBox(height: 12));
    if (_india) {
      children.add(
        _pickerTile(
          p,
          key: 'profile-state',
          icon: Icons.map_outlined,
          label: 'राज्य *',
          value: _stateOtherMode
              ? 'अन्य (Other)'
              : (st != null ? '${st.en}  ·  ${st.hi}' : _state),
          placeholder: 'राज्य चुनें',
          onTap: _pickState,
        ),
      );
      if (_stateOtherMode) {
        children.addAll([
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('profile-state-other'),
            controller: _stateOther,
            style: style,
            textCapitalization: TextCapitalization.words,
            decoration: _dec(
              p,
              'राज्य का नाम *',
              'राज्य लिखें',
              icon: Icons.edit_outlined,
            ),
          ),
        ]);
      }
      children.add(const SizedBox(height: 12));
      if (!_cityOther && !_stateOtherMode) {
        String? cityHi;
        if (st != null) {
          for (final c in st.places) {
            if (c.en == _city.text) cityHi = c.hi;
          }
        }
        children.add(
          _pickerTile(
            p,
            key: 'profile-city',
            icon: Icons.location_city_rounded,
            label: 'शहर / ज़िला *',
            value: _city.text.isEmpty
                ? ''
                : (cityHi != null ? '${_city.text}  ·  $cityHi' : _city.text),
            placeholder: st == null ? 'पहले राज्य चुनें' : 'शहर / ज़िला चुनें',
            onTap: _pickCity,
            disabled: st == null,
          ),
        );
      } else {
        children.addAll([
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextField(
                  key: const ValueKey('profile-district'),
                  controller: _district,
                  style: style,
                  textCapitalization: TextCapitalization.words,
                  decoration: _dec(p, 'ज़िला *', 'ज़िला'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  key: const ValueKey('profile-city'),
                  controller: _city,
                  style: style,
                  textCapitalization: TextCapitalization.words,
                  decoration: _dec(p, 'शहर / गाँव *', 'शहर'),
                ),
              ),
            ],
          ),
          if (!_stateOtherMode && st != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: const ValueKey('profile-city-back-to-list'),
                onPressed: () => setState(() {
                  _cityOther = false;
                  _city.clear();
                  _district.clear();
                }),
                icon: Icon(Icons.list_alt_rounded, size: 18, color: p.primary),
                label: Text(
                  'सूची से चुनें',
                  style: GText.sans(
                    size: 13.5,
                    color: p.primary,
                    weight: FontWeight.w600,
                  ),
                ),
              ),
            ),
        ]);
      }
    } else {
      children.addAll([
        TextField(
          key: const ValueKey('profile-state'),
          controller: _stateOther,
          onChanged: (v) => _state = v,
          style: style,
          textCapitalization: TextCapitalization.words,
          decoration: _dec(
            p,
            'राज्य / प्रांत *',
            'State',
            icon: Icons.map_outlined,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextField(
                key: const ValueKey('profile-district'),
                controller: _district,
                style: style,
                textCapitalization: TextCapitalization.words,
                decoration: _dec(p, 'ज़िला *', 'District'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                key: const ValueKey('profile-city'),
                controller: _city,
                style: style,
                textCapitalization: TextCapitalization.words,
                decoration: _dec(p, 'शहर *', 'City'),
              ),
            ),
          ],
        ),
      ]);
    }
    if (_india) {
      children.addAll([
        const SizedBox(height: 10),
        Row(
          children: [
            Icon(Icons.touch_app_outlined, size: 16, color: p.muted),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'बस सूची में से चुनें — टाइप करने की ज़रूरत नहीं।',
                style: GText.sans(size: 12.5, color: p.muted),
              ),
            ),
          ],
        ),
      ]);
    }
    return _card(
      p,
      icon: Icons.place_outlined,
      title: 'पता / स्थान',
      children: children,
    );
  }

  String _countryLabel(String c) {
    for (final x in kCountries) {
      if (x.en.toLowerCase() == c.trim().toLowerCase()) {
        return '${x.en}  ·  ${x.hi}';
      }
    }
    return c;
  }

  Widget _pickerTile(
    _Palette p, {
    required String key,
    required IconData icon,
    required String label,
    required String value,
    required String placeholder,
    required VoidCallback onTap,
    bool disabled = false,
  }) {
    final empty = value.isEmpty;
    return Material(
      color: disabled ? p.field.withValues(alpha: 0.6) : p.field,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        key: ValueKey(key),
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: p.border),
          ),
          child: Row(
            children: [
              Icon(
                icon,
                size: 21,
                color: disabled ? p.muted.withValues(alpha: 0.6) : p.accent,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: GText.sans(
                        size: 12,
                        color: p.muted,
                        weight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      empty ? placeholder : value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GText.sans(
                        size: 15.5,
                        color: empty ? p.muted.withValues(alpha: 0.8) : p.text,
                        weight: empty ? FontWeight.w400 : FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.keyboard_arrow_down_rounded, color: p.muted),
            ],
          ),
        ),
      ),
    );
  }

  Widget _submitButton() {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: const LinearGradient(
          colors: [GColors.maroon, GColors.maroonLight],
        ),
        boxShadow: [
          BoxShadow(
            color: GColors.maroon.withValues(alpha: 0.3),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: const ValueKey('profile-save'),
          borderRadius: BorderRadius.circular(16),
          onTap: _saving ? null : _submit,
          child: SizedBox(
            height: 54,
            child: Center(
              child: _saving
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.4,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          'सहेजा जा रहा है…',
                          style: GText.sans(
                            size: 16.5,
                            weight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    )
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.check_circle_outline_rounded,
                          color: Colors.white,
                          size: 22,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'जानकारी सहेजें',
                          style: GText.sans(
                            size: 17,
                            weight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

Future<IndiaPlace?> _showPicker(
  BuildContext context, {
  required String title,
  required List<IndiaPlace> items,
  required String selected,
  bool allowOther = false,
  Map<String, String> badges = const {},
}) {
  return showModalBottomSheet<IndiaPlace>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _PickerSheet(
      title: title,
      items: items,
      selected: selected,
      allowOther: allowOther,
      badges: badges,
    ),
  );
}

class _PickerSheet extends StatefulWidget {
  const _PickerSheet({
    required this.title,
    required this.items,
    required this.selected,
    required this.allowOther,
    required this.badges,
  });

  final String title;
  final List<IndiaPlace> items;
  final String selected;
  final bool allowOther;
  final Map<String, String> badges;

  @override
  State<_PickerSheet> createState() => _PickerSheetState();
}

class _PickerSheetState extends State<_PickerSheet> {
  final _q = TextEditingController();

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = _Palette.of(context);
    final list = widget.items.where((e) => e.matches(_q.text)).toList();
    final h = MediaQuery.of(context).size.height;
    final inset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: inset),
      child: SizedBox(
        height: h * 0.78,
        child: Material(
          color: p.card,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 44,
                height: 5,
                decoration: BoxDecoration(
                  color: p.border,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 8, 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.title,
                        style: GText.sans(
                          size: 17,
                          weight: FontWeight.w700,
                          color: p.text,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.close_rounded, color: p.muted),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: TextField(
                  key: const ValueKey('picker-search'),
                  controller: _q,
                  onChanged: (_) => setState(() {}),
                  style: GText.sans(size: 15, color: p.text),
                  decoration: InputDecoration(
                    hintText: 'खोजें… (हिंदी / English)',
                    hintStyle: GText.sans(size: 14.5, color: p.muted),
                    prefixIcon: Icon(Icons.search_rounded, color: p.muted),
                    filled: true,
                    fillColor: p.field,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 13,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: p.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: p.border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: p.primary, width: 1.6),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: list.isEmpty
                    ? Center(
                        child: Text(
                          'कोई परिणाम नहीं मिला',
                          style: GText.sans(size: 14, color: p.muted),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                        itemCount: list.length,
                        separatorBuilder: (_, _) => Divider(
                          height: 1,
                          color: p.border.withValues(alpha: 0.6),
                        ),
                        itemBuilder: (_, i) {
                          final e = list[i];
                          final sel =
                              e.en.toLowerCase() ==
                                  widget.selected.trim().toLowerCase() ||
                              e.hi == widget.selected.trim();
                          final badge = widget.badges[e.en];
                          return ListTile(
                            key: ValueKey('picker-item-${e.en}'),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            selected: sel,
                            selectedTileColor: p.soft,
                            leading: CircleAvatar(
                              radius: 17,
                              backgroundColor: sel ? GColors.maroon : p.soft,
                              child: Text(
                                e.hi.isNotEmpty
                                    ? e.hi.substring(0, 1)
                                    : e.en.substring(0, 1),
                                style: GText.sans(
                                  size: 14,
                                  weight: FontWeight.w700,
                                  color: sel ? Colors.white : p.primary,
                                ),
                              ),
                            ),
                            title: Text(
                              e.en,
                              style: GText.sans(
                                size: 15.5,
                                weight: sel ? FontWeight.w700 : FontWeight.w500,
                                color: p.text,
                              ),
                            ),
                            subtitle: e.hi == e.en
                                ? null
                                : Text(
                                    e.hi,
                                    style: GText.sans(size: 13, color: p.muted),
                                  ),
                            trailing: sel
                                ? const Icon(
                                    Icons.check_circle_rounded,
                                    color: GColors.saffron,
                                  )
                                : (badge != null
                                      ? Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: p.soft,
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                          ),
                                          child: Text(
                                            'केंद्र शासित',
                                            style: GText.sans(
                                              size: 11,
                                              color: p.muted,
                                            ),
                                          ),
                                        )
                                      : null),
                            onTap: () => Navigator.of(context).pop(e),
                          );
                        },
                      ),
              ),
              if (widget.allowOther)
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                    child: OutlinedButton.icon(
                      key: const ValueKey('picker-other'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(46),
                        side: BorderSide(
                          color: p.primary.withValues(alpha: 0.5),
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: () => Navigator.of(
                        context,
                      ).pop(const IndiaPlace(kOtherPlace, '')),
                      icon: Icon(
                        Icons.edit_outlined,
                        size: 18,
                        color: p.primary,
                      ),
                      label: Text(
                        'सूची में नहीं है? अन्य / खुद लिखें',
                        style: GText.sans(
                          size: 14,
                          weight: FontWeight.w600,
                          color: p.primary,
                        ),
                      ),
                    ),
                  ),
                )
              else
                const SafeArea(top: false, child: SizedBox(height: 8)),
            ],
          ),
        ),
      ),
    );
  }
}
