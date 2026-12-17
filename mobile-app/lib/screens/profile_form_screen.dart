import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../core/api.dart';
import '../core/app_state.dart';
import '../core/form_conditions.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/photo_cropper.dart';
import '../widgets/pickers.dart';
import 'auth_screens.dart';
import 'info_screens.dart';
import 'my_profile_screen.dart';

class _Picked {
  _Picked(this.name, this.bytes);
  final String name;
  final Uint8List bytes;
  // The part shown on proposal cards, chosen like a WhatsApp picture.
  Crop? crop;
}

/// The website's step-by-step profile form (components/forms/ProfileWizard.jsx), built from the
/// form definition the website sends, so both always ask exactly the same questions.
///
/// Without [code] it submits a new profile; with [code] it edits one, using the member's account
/// or the profile's private manage link ([token]).
class ProfileFormScreen extends StatefulWidget {
  const ProfileFormScreen({super.key, this.code, this.token, this.initial, this.photos = const [], this.photoPublic = true, this.verification = 'not_submitted'});
  final String? code;
  final String? token;
  final Json? initial;
  final List<Json> photos;
  final bool photoPublic;
  final String verification;

  bool get editing => code != null;

  @override
  State<ProfileFormScreen> createState() => _ProfileFormScreenState();
}

class _ProfileFormScreenState extends State<ProfileFormScreen> {
  late final List<Json> sections = ((app.config['form'] as List?) ?? []).cast<Map>().map((item) => item.cast<String, dynamic>()).toList();
  final Map<String, String> values = {};
  Map<String, String> errors = {};
  int step = 0;
  bool busy = false;
  String? message;
  final List<_Picked> photos = [];
  final List<int> removed = [];
  // Photos already on file whose card picture was adjusted.
  final Map<int, Crop> recrops = {};
  _Picked? front;
  _Picked? back;
  late bool showPhoto = widget.photoPublic;
  // The two declarations of the last step; the profile is sent with consent only when both are ticked.
  bool confirmTrue = false;
  bool confirmUse = false;
  bool get consent => confirmTrue && confirmUse;
  final scroll = ScrollController();
  final picker = ImagePicker();
  // Bumped after a pasted biodata fills the form, so the text boxes show the new values.
  int pasteRound = 0;
  List<String> unplaced = [];
  // The documents step asks first: photos only if wanted, the CNIC only for the blue tick.
  late String wantPhotos = widget.photos.isNotEmpty ? 'yes' : '';
  String applyTick = '';
  bool verifyConsent = false;

  // The conditional questionnaire (lib/core/form_conditions.dart): only questions that apply are shown.
  late final List<Map> allFields = [for (final section in sections) ...((section['fields'] as List?) ?? []).cast<Map>()];
  Countries get countries => ((app.config['countries'] as List?) ?? []).cast<Map>();
  Set<String> get visible => visibleFieldNames(allFields, values, countries);
  bool _shows(Map field) => field['type'] == 'derived' || visible.contains('${field['name']}');
  /// The answers to send: questions that no longer apply go as blank, so stale answers are not saved.
  Map<String, String> get sendable {
    final shown = visible;
    return {for (final entry in values.entries) entry.key: allFields.any((field) => field['name'] == entry.key) && !shown.contains(entry.key) ? '' : entry.value};
  }

  int get maxPhotos => (app.config['maxPhotos'] as num?)?.toInt() ?? 6;
  bool get draftable => !widget.editing;

  @override
  void initState() {
    super.initState();
    final start = <String, Object?>{
      if (!widget.editing && app.signedIn) 'contact_email': app.user?['email'],
      if (!widget.editing && app.signedIn) 'contact_phone': app.user?['phone'],
      ...?widget.initial,
      if (draftable) ...?app.formDraft,
    };
    start.forEach((key, value) {
      if (value != null) values[key] = '$value';
    });
  }

  void _change(String name, String value) {
    setState(() {
      values[name] = value;
      errors.remove(name);
    });
    if (draftable) app.saveFormDraft(values);
  }

  /// Paste a biodata from WhatsApp, Word or a PDF; the website reads it and fills the form. Nothing is sent
  /// until the member checks every step and submits.
  Future<void> _paste() async {
    final input = TextEditingController();
    final text = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (sheet) => Padding(
        padding: EdgeInsets.fromLTRB(18, 18, 18, 18 + MediaQuery.of(sheet).viewInsets.bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Tx(tr('Paste biodata'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.navy)),
          const SizedBox(height: 6),
          Tx(tr('Copy your biodata from WhatsApp, Word, a PDF or anywhere else and paste it here. Urdu and English both work. The form below is filled in for you; nothing is sent until you check it and press Submit.'), style: const TextStyle(fontSize: 12.5, color: AppColors.muted, height: 1.45)),
          const SizedBox(height: 12),
          TextField(controller: input, minLines: 8, maxLines: 14, maxLength: 20000, decoration: const InputDecoration(hintText: 'Name: …\nAge: …\nCity: …', counterText: '')),
          const SizedBox(height: 12),
          AppButton('Read biodata', icon: Icons.auto_fix_high_rounded, tone: Tone.gold, expand: true, onPressed: () => Navigator.pop(sheet, input.text)),
        ]),
      ),
    );
    input.dispose();
    if (text == null || text.trim().isEmpty || !mounted) return;
    setState(() { busy = true; message = null; });
    try {
      final result = await app.api.post('form/read-biodata', {'text': text});
      final read = ((result['values'] as Map?) ?? {}).cast<String, dynamic>();
      setState(() {
        read.forEach((key, value) {
          if (value != null && '$value'.isNotEmpty) values[key] = '$value';
        });
        errors = {};
        unplaced = ((result['unassigned'] as List?) ?? []).map((line) => '$line').toList();
        pasteRound++;
      });
      if (draftable) app.saveFormDraft(values);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('{count} details filled in.', {'count': read.length}))));
    } on ApiException catch (error) {
      setState(() => message = error.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Json get section => sections[step];
  // Each section's own colour from the website's form ("#1f5f99"), so the steps read as separate parts.
  Color _accent(Object? item) {
    final hex = '${(item as Map?)?['color'] ?? ''}'.replaceFirst('#', '');
    return hex.length == 6 ? Color(int.parse('FF$hex', radix: 16)) : AppColors.navy;
  }
  // The questions of this step that apply (the second half of a pair is counted with the first).
  List<Map> get _stepQuestions => ((section['fields'] as List?) ?? []).cast<Map>().where((field) => field['type'] != 'derived' && field['paired'] != true && _shows(field)).toList();
  bool get last => step == sections.length - 1;

  void _goTo(int next) {
    setState(() { step = next; message = null; });
    if (scroll.hasClients) scroll.jumpTo(0);
  }

  Future<void> _next() async {
    FocusScope.of(context).unfocus();
    setState(() => busy = true);
    try {
      final result = await app.api.post('form/validate', {'section': section['key'], 'values': sendable});
      final stepErrors = ((result['errors'] as Map?) ?? {}).map((key, value) => MapEntry('$key', '$value'));
      if (stepErrors.isNotEmpty) {
        setState(() { errors = stepErrors; message = 'Please correct the highlighted fields.'; });
      } else {
        setState(() => errors = {});
        _goTo(step + 1);
      }
    } on ApiException catch (error) {
      setState(() => message = error.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _submit() async {
    if (!widget.editing && !consent) {
      setState(() => message = 'Please tick both statements of the declaration to submit.');
      return;
    }
    final sendCnic = applyTick == 'yes';
    if (sendCnic && (front == null) != (back == null)) {
      setState(() => message = 'Please upload both the front and the back of the CNIC.');
      return;
    }
    if (sendCnic && front != null && !verifyConsent) {
      setState(() => message = 'Please authorise Al Zaujain to verify your information and documents.');
      return;
    }
    final sendPhotos = wantPhotos == 'yes';
    setState(() { busy = true; message = null; });
    final fields = <MapEntry<String, String>>[
      MapEntry('data', jsonEncode(sendable)),
      MapEntry('photo_public', showPhoto ? 'yes' : 'no'),
      if (consent) const MapEntry('consent', 'yes'),
      if (widget.token != null) MapEntry('manage_token', widget.token!),
      for (final id in removed) MapEntry('remove_photo', '$id'),
      if (sendPhotos) for (final photo in photos) MapEntry('photo_crop', photo.crop == null ? '' : cropJson(photo.crop!)),
      if (sendCnic && verifyConsent) const MapEntry('verify_consent', 'yes'),
      for (final entry in recrops.entries) MapEntry('recrop', '${entry.key}|${cropJson(entry.value)}'),
    ];
    final files = [
      if (sendPhotos) for (final photo in photos) UploadFile('photos', photo.bytes, photo.name),
      if (sendCnic && front != null) UploadFile('cnic_front', front!.bytes, front!.name),
      if (sendCnic && back != null) UploadFile('cnic_back', back!.bytes, back!.name),
    ];
    try {
      final result = await app.api.multipart(widget.editing ? 'profiles/${widget.code}' : 'profiles', fields, files);
      if (!mounted) return;
      if (widget.editing) {
        showMessage(context, '${result['message']}');
        Navigator.pop(context, true);
        return;
      }
      await app.saveFormDraft(null);
      final code = '${result['code']}';
      final token = result['manageToken'] as String?;
      if (token != null) await app.rememberManageLink(code, token, values['full_name']?.trim() ?? code);
      if (!mounted) return;
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => _Submitted(code: code, token: token)));
    } on ApiException catch (error) {
      setState(() {
        message = error.message;
        errors = error.errors;
        final first = sections.indexWhere((item) => ((item['fields'] as List?) ?? []).any((field) => errors.containsKey(field['name'])));
        if (first >= 0) step = first;
      });
      if (scroll.hasClients) scroll.jumpTo(0);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<_Picked?> _pickOne() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.photo_camera_rounded), title: Text(tr('Take a photo')), onTap: () => Navigator.pop(sheet, ImageSource.camera)),
          ListTile(leading: const Icon(Icons.photo_library_rounded), title: Text(tr('Choose from gallery')), onTap: () => Navigator.pop(sheet, ImageSource.gallery)),
        ]),
      ),
    );
    if (source == null) return null;
    final file = await picker.pickImage(source: source, maxWidth: 2200, maxHeight: 2200, imageQuality: 88);
    if (file == null) return null;
    return _Picked(file.name.isEmpty ? 'photo.jpg' : file.name, await file.readAsBytes());
  }

  Future<void> _addPhotos(int remaining) async {
    final files = await picker.pickMultiImage(maxWidth: 2200, maxHeight: 2200, imageQuality: 88, limit: remaining > 1 ? remaining : null);
    final added = <_Picked>[];
    for (final file in files.take(remaining)) {
      added.add(_Picked(file.name.isEmpty ? 'photo.jpg' : file.name, await file.readAsBytes()));
    }
    setState(() => photos.addAll(added));
    // Each new photo opens the cropper in turn, like choosing a WhatsApp picture.
    for (final photo in added) {
      if (!mounted) return;
      final crop = await cropPhoto(context, MemoryImage(photo.bytes));
      if (crop != null) setState(() => photo.crop = crop);
    }
  }

  ImageProvider _existing(Json photo) => NetworkImage(app.api.absolute('${photo['file']}'), headers: app.api.authHeaders);

  @override
  Widget build(BuildContext context) {
    final title = widget.editing ? tr('Edit profile {code}', {'code': widget.code}) : tr(app.signedIn ? 'Create your biodata' : 'Submit a profile');
    return PopScope(
      canPop: step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _goTo(step - 1);
      },
      child: Scaffold(
        backgroundColor: AppColors.cream,
        appBar: AppBar(title: Text(title)),
        body: ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(16, 14, 16, 30), children: [
          if (step == 0 && !widget.editing) ...[
            Tx(tr(app.signedIn ? 'Fields marked with a lock are never shown publicly.' : 'No account needed. Fields marked with a lock are never shown publicly.'), style: const TextStyle(fontSize: 13, color: AppColors.muted)),
            const SizedBox(height: 10),
            AppButton('Paste biodata', icon: Icons.content_paste_rounded, tone: Tone.gold, expand: true, busy: busy, onPressed: busy ? null : _paste),
            const SizedBox(height: 6),
            Tx(tr('Quick profile import'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
            if (unplaced.isNotEmpty) ...[
              const SizedBox(height: 10),
              Notice('${tr('These lines could not be placed automatically. Please add them in the right fields yourself:')}\n• ${unplaced.join('\n• ')}', warning: true),
            ],
            const SizedBox(height: 12),
          ],
          if (widget.editing) Padding(padding: const EdgeInsets.only(bottom: 12), child: Tx(tr('Editing a live profile sends it back to our team for review.'), style: const TextStyle(fontSize: 13, color: AppColors.muted))),
          Row(children: [
            for (var i = 0; i < sections.length; i++)
              Expanded(
                child: GestureDetector(
                  onTap: i == step ? null : () => _goTo(i),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Container(
                      height: i == step ? 9 : 6,
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      decoration: BoxDecoration(color: i == step ? _accent(sections[i]) : i < step ? _accent(sections[i]).withValues(alpha: 0.6) : const Color(0xFFE6DDCC), borderRadius: BorderRadius.circular(6)),
                    ),
                  ),
                ),
              ),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: Text(tr('STEP {step} OF {total}', {'step': step + 1, 'total': sections.length}), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 1, color: _accent(section)))),
            if (_stepQuestions.isNotEmpty) Text(tr('{answered} of {total} questions answered', {'answered': _stepQuestions.where((field) => (values['${field['name']}'] ?? '').trim().isNotEmpty).length, 'total': _stepQuestions.length}), style: const TextStyle(fontSize: 11, color: AppColors.muted)),
          ]),
          const SizedBox(height: 12),
          Panel(
            padding: const EdgeInsets.all(18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsetsDirectional.fromSTEB(14, 10, 12, 10),
                    decoration: BoxDecoration(
                      color: Color.lerp(_accent(section), Colors.white, 0.91),
                      border: BorderDirectional(start: BorderSide(color: _accent(section), width: 4)),
                    ),
                    child: Row(children: [
                      Expanded(child: Tx(tr('${section['title']}'), style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: _accent(section)))),
                      UrduLine('${section['ur']}', size: 14),
                    ]),
                  ),
                ),
              ),
              for (final field in ((section['fields'] as List?) ?? []).cast<Map>().where(_shows)) _field(field.cast<String, dynamic>()),
              if (last) _documents(),
              if (message != null) ...[const SizedBox(height: 8), Notice(message!)],
              const SizedBox(height: 18),
              Row(children: [
                if (step > 0) ...[AppButton('Back', tone: Tone.outline, icon: Icons.arrow_back_rounded, onPressed: busy ? null : () => _goTo(step - 1)), const SizedBox(width: 10)],
                Expanded(
                  child: last
                      ? AppButton(busy ? 'Saving…' : widget.editing ? 'Save changes' : 'Submit profile', tone: Tone.gold, trailing: Icons.check_rounded, busy: busy, expand: true, onPressed: _submit)
                      : AppButton('Continue', trailing: Icons.arrow_forward_rounded, busy: busy, expand: true, onPressed: _next),
                ),
              ]),
              // Every question is optional, so a family can leave a whole section for later.
              if (!last)
                Center(
                  child: TextButton(
                    onPressed: busy ? null : () => _goTo(step + 1),
                    child: Text(tr('Skip this section'), style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: AppColors.muted, decoration: TextDecoration.underline)),
                  ),
                ),
            ]),
          ),
        ]),
      ),
    );
  }

  List<Option> _countryOptions() => ((app.config['countries'] as List?) ?? []).cast<Map>().map((country) => Option('${country['name']}', tr('${country['name']}'))).toList();

  String? _countryNameOf(String? id) {
    for (final country in ((app.config['countries'] as List?) ?? []).cast<Map>()) {
      if ('${country['id']}' == id) return '${country['name']}';
    }
    return null;
  }

  List<Option> _suggestions(String kind) {
    switch (kind) {
      case 'castes':
        return optionsFrom(app.config['castes']);
      case 'nationalities':
        return optionsFrom(app.config['nationalities']);
      case 'marriage-places':
        final names = <String>{...((app.config['marriageLocations'] as List?) ?? []).map((item) => '$item'), ..._countryOptions().map((option) => option.value)};
        return names.map(Option.new).toList();
      default:
        final country = _countryNameOf(values['country_id']);
        final seen = <String>{};
        return [
          for (final city in ((app.config['cities'] as List?) ?? []).cast<Map>())
            if ((country == null || city['country'] == country) && seen.add('${city['name']}')) Option('${city['name']}', tr('${city['name']}'), country == null ? tr('${city['country']}') : null),
        ];
    }
  }

  Widget _field(Json field) {
    // A "from – to" question (preferred age, preferred height): one label, two boxes side by side.
    if (field['paired'] == true) return const SizedBox.shrink();
    if (field['pair'] != null) {
      final captions = ((field['pairLabels'] as List?) ?? const ['From', 'To']).map((item) => '$item').toList();
      final all = [for (final section in sections) ...((section['fields'] as List?) ?? []).cast<Map>()];
      final second = all.firstWhere((item) => item['name'] == field['pair'], orElse: () => {...field, 'name': field['pair']}).cast<String, dynamic>();
      Widget half(Json item, String caption) => _field({...item, 'pair': null, 'paired': null, 'label': caption, 'hint': null, 'required': false});
      return Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr('${field['label']}'), style: TextStyle(fontFamily: headFont, fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.navy)),
          const SizedBox(height: 6),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: half(field, captions[0])),
            const SizedBox(width: 12),
            Expanded(child: half(second, captions.length > 1 ? captions[1] : 'To')),
          ]),
        ]),
      );
    }
    final name = '${field['name']}';
    final label = '${field['label']}';
    final required = field['required'] == true;
    final locked = field['private'] == true;
    final hint = field['hint'] as String?;
    final error = errors[name];
    final value = values[name] ?? '';
    switch (field['type']) {
      case 'derived':
        final dob = DateTime.tryParse(values['date_of_birth'] ?? '');
        int? age;
        if (dob != null) {
          final now = DateTime.now();
          age = now.year - dob.year - ((now.month < dob.month || (now.month == dob.month && now.day < dob.day)) ? 1 : 0);
        }
        return FieldShell(label: 'Age', child: Container(width: double.infinity, padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: AppColors.cream, borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFFDCE0DC))), child: Text(age == null ? tr('Calculated from date of birth') : '$age')));
      case 'select':
        // Choose from the list or type your own; gender and height must be one of the list.
        final strict = field['strict'] == true || field['numeric'] == true;
        return PickerField(label: label, required: required, locked: locked, hint: hint, error: error, options: optionsFrom(allowedOptions(field, values, countries)), value: value, anyLabel: required ? null : 'Not specified', allowCustom: !strict, placeholder: strict ? 'Select' : 'Choose, or type your own', onChanged: (picked) => _change(name, picked));
      case 'country':
        final countries = ((app.config['countries'] as List?) ?? []).cast<Map>().map((country) => Option('${country['id']}', tr('${country['name']}'))).toList();
        // A country from the list, or one the family types themselves (the website adds it).
        return PickerField(label: label, required: required, locked: locked, hint: hint, error: error, options: countries, value: value, allowCustom: true, placeholder: 'Choose, or type your country', onChanged: (picked) {
          _change(name, picked);
          final city = values['city'];
          final country = _countryNameOf(picked);
          if (city != null && city.isNotEmpty && country != null && ((app.config['cities'] as List?) ?? []).cast<Map>().any((item) => item['name'] == city) && !((app.config['cities'] as List?) ?? []).cast<Map>().any((item) => item['name'] == city && item['country'] == country)) {
            _change('city', '');
          }
        });
      case 'country-name':
        return PickerField(label: label, required: required, locked: locked, hint: hint, error: error, options: _countryOptions(), value: value, anyLabel: required ? null : 'Not specified', allowCustom: true, placeholder: 'Type or choose', onChanged: (picked) => _change(name, picked));
      case 'date':
        return FieldShell(
          label: label,
          required: required,
          locked: locked,
          hint: hint,
          error: error,
          child: InkWell(
            onTap: () async {
              final now = DateTime.now();
              final current = DateTime.tryParse(value);
              final picked = await showDatePicker(
                context: context,
                initialDate: current ?? DateTime(now.year - 25, 1, 1),
                firstDate: DateTime(now.year - 100),
                lastDate: now,
                initialEntryMode: DatePickerEntryMode.calendarOnly,
                helpText: tr(label),
              );
              if (picked != null) _change(name, '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}');
            },
            child: InputDecorator(
              isEmpty: value.isEmpty,
              decoration: InputDecoration(hintText: 'YYYY-MM-DD', errorText: error == null ? null : '', errorStyle: const TextStyle(height: 0, fontSize: 0), suffixIcon: const Icon(Icons.calendar_month_rounded, color: AppColors.muted)),
              child: value.isEmpty ? null : Text(formatDate(value), style: const TextStyle(fontSize: 15)),
            ),
          ),
        );
      default:
        final suggest = field['suggest'] as String?;
        if (suggest != null) {
          return PickerField(label: label, required: required, locked: locked, hint: hint, error: error, options: _suggestions(suggest), value: value, allowCustom: true, anyLabel: required ? null : 'Not specified', placeholder: field['placeholder'] as String? ?? 'Type or choose', onChanged: (picked) => _change(name, picked));
        }
        return TextInput(
          key: ValueKey('$name-$step-$pasteRound'),
          label: label,
          required: required,
          locked: locked,
          hint: hint,
          error: error,
          initial: value,
          placeholder: field['placeholder'] as String?,
          maxLength: (field['max'] as num?)?.toInt(),
          lines: field['type'] == 'textarea' ? ((field['rows'] as num?)?.toInt() ?? 4) : 1,
          keyboard: switch (field['type']) {
            'number' => TextInputType.number,
            'email' => TextInputType.emailAddress,
            _ => field['pattern'] == 'phone' ? TextInputType.phone : null,
          },
          onChanged: (text) => _change(name, text),
        );
    }
  }

  List<Widget> _photoSection(List<Json> kept, int remaining) => [
      if (kept.isNotEmpty) ...[
        Text(tr('Current photos'), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        Wrap(spacing: 10, runSpacing: 10, children: [
          for (final photo in kept)
            Column(children: [
              recrops[(photo['id'] as num).toInt()] != null
                  ? CropPreview(image: _existing(photo), crop: recrops[(photo['id'] as num).toInt()])
                  : ClipOval(child: NetImage('${photo['thumb']}', width: 88, height: 88)),
              TextButton(
                onPressed: () async {
                  final id = (photo['id'] as num).toInt();
                  final crop = await cropPhoto(context, _existing(photo), initial: recrops[id]);
                  if (crop != null) setState(() => recrops[id] = crop);
                },
                child: Text(tr('Adjust card photo'), style: const TextStyle(fontSize: 12)),
              ),
              TextButton(onPressed: () => setState(() => removed.add((photo['id'] as num).toInt())), child: Text(tr('Remove'), style: const TextStyle(color: AppColors.red, fontSize: 12))),
            ]),
        ]),
        const SizedBox(height: 8),
      ],
      Text(tr('Profile photographs'), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
      const SizedBox(height: 6),
      Wrap(spacing: 10, runSpacing: 10, children: [
        for (final photo in photos)
          Stack(children: [
            InkWell(
              customBorder: const CircleBorder(),
              onTap: () async {
                final crop = await cropPhoto(context, MemoryImage(photo.bytes), initial: photo.crop);
                if (crop != null) setState(() => photo.crop = crop);
              },
              child: Tooltip(message: tr('Adjust'), child: CropPreview(image: MemoryImage(photo.bytes), crop: photo.crop)),
            ),
            PositionedDirectional(end: 2, top: 2, child: InkWell(onTap: () => setState(() => photos.remove(photo)), child: Container(decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle), child: const Icon(Icons.close_rounded, size: 18, color: AppColors.red)))),
          ]),
        if (remaining > 0)
          Semantics(
            button: true,
            label: tr('Add photos'),
            child: InkWell(
              onTap: () => _addPhotos(remaining),
              child: Container(width: 88, height: 88, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10), border: Border.all(color: AppColors.line)), child: const Icon(Icons.add_a_photo_rounded, color: AppColors.gold)),
            ),
          ),
      ]),
      const SizedBox(height: 6),
      Tx(tr('JPG, PNG or WebP, up to 8 MB each. You can add {count} more.', {'count': remaining < 0 ? 0 : remaining}), style: const TextStyle(fontSize: 12, color: AppColors.muted)),
      // The privacy choice only matters once there are photos.
      if (kept.isNotEmpty || photos.isNotEmpty)
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: !showPhoto,
          onChanged: (checked) => setState(() => showPhoto = !(checked ?? false)),
          title: Tx(tr('Keep my photographs private and share them only through Al Zaujain Marriage Bureau.'), style: const TextStyle(fontSize: 13)),
        ),
  ];

  Widget _verification() =>
      Container(
        padding: const EdgeInsets.all(16),
        margin: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(color: AppColors.sand, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.sandLine)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [const Icon(Icons.verified_rounded, color: AppColors.verified, size: 18), const SizedBox(width: 6), Expanded(child: Text(tr('Get the blue verified tick (optional)'), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)))]),
          const SizedBox(height: 6),
          Tx(tr('Upload your CNIC so our team can verify this profile. It is encrypted, never shown publicly, and only administrators can open it.'), style: const TextStyle(fontSize: 12.5, color: AppColors.muted, height: 1.5)),
          if (widget.verification == 'verified') Padding(padding: const EdgeInsets.only(top: 8), child: Text(tr('This profile is verified. Uploading a new CNIC restarts the review.'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.green))),
          if (widget.verification == 'pending') Padding(padding: const EdgeInsets.only(top: 8), child: Text(tr('Your CNIC is waiting for review.'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.goldText))),
          const SizedBox(height: 12),
          _yesNo('Would you like to apply for the blue verified tick?', applyTick, (value) => applyTick = value),
          if (applyTick == 'yes') ...[
            // Both sides of the CNIC, always together.
            Row(children: [
              Expanded(child: _cnicButton('CNIC front', front, (file) => setState(() => front = file))),
              const SizedBox(width: 10),
              Expanded(child: _cnicButton('CNIC back', back, (file) => setState(() => back = file))),
            ]),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: verifyConsent,
              onChanged: (checked) => setState(() => verifyConsent = checked ?? false),
              title: Tx(tr('I authorise Al Zaujain Marriage Bureau to verify the information and documents I have submitted.'), style: const TextStyle(fontSize: 12.5, height: 1.5)),
            ),
          ],
        ]),
      );

  /// A yes/no question as two large buttons.
  Widget _yesNo(String question, String value, ValueChanged<String> onChanged, {String? hint}) {
    Widget choice(String key, String label) => Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Semantics(
              selected: value == key,
              button: true,
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => setState(() => onChanged(key)),
                child: Container(
                  height: 48,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: value == key ? AppColors.navy : Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: value == key ? AppColors.navy : AppColors.line, width: 2)),
                  child: Text(tr(label), style: TextStyle(fontWeight: FontWeight.w700, color: value == key ? Colors.white : AppColors.navy)),
                ),
              ),
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Tx(tr(question), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        Row(children: [choice('yes', 'Yes'), choice('no', 'No')]),
        if (hint != null) Padding(padding: const EdgeInsets.only(top: 4), child: Tx(tr(hint), style: const TextStyle(fontSize: 12, color: AppColors.muted))),
      ]),
    );
  }

  Widget _documents() {
    final kept = widget.photos.where((photo) => !removed.contains((photo['id'] as num).toInt())).toList();
    final remaining = maxPhotos - kept.length - photos.length;
    final photosOn = wantPhotos == 'yes';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _yesNo('Would you like to upload additional photographs?', wantPhotos, (value) => wantPhotos = value, hint: 'You can add up to 6 photos, including a full-length photograph. You can also add them later.'),
      if (photosOn) ..._photoSection(kept, remaining),
      _verification(),
      // Section 7 of the questionnaire: both statements are needed to submit.
      if (!widget.editing) _declaration(),
    ]);
  }

  Widget _declaration() {
    Widget statement(String text, bool value, ValueChanged<bool> onChanged) => CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          controlAffinity: ListTileControlAffinity.leading,
          value: value,
          onChanged: (checked) => setState(() => onChanged(checked ?? false)),
          title: Tx(text, style: const TextStyle(fontSize: 13, height: 1.5)),
        );
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 12, 6),
      decoration: const BoxDecoration(
        color: Color(0xFFEEF2F7),
        borderRadius: BorderRadius.all(Radius.circular(12)),
        border: BorderDirectional(start: BorderSide(color: AppColors.navy, width: 4)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(tr('Declaration and privacy consent'), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.navy)),
        const UrduLine('اقرار اور رازداری کی اجازت', size: 13),
        statement(tr('I confirm that all the information I have provided is correct.'), confirmTrue, (value) => confirmTrue = value),
        statement('${tr('I authorise Al Zaujain Marriage Bureau to use my profile for matrimonial matching, and I accept the')} ${tr('privacy policy')} ${tr('and')} ${tr('terms')}.', confirmUse, (value) => confirmUse = value),
        Row(children: [
          TextButton(onPressed: () => push(context, const LegalScreen(kind: 'privacy')), child: Text(tr('privacy policy'))),
          TextButton(onPressed: () => push(context, const LegalScreen(kind: 'terms')), child: Text(tr('terms'))),
        ]),
      ]),
    );
  }

  Widget _cnicButton(String label, _Picked? file, ValueChanged<_Picked?> onPicked) {
    return Semantics(button: true, label: tr(label), child: InkWell(
      onTap: () async {
        final picked = await _pickOne();
        if (picked != null) onPicked(picked);
      },
      child: Container(
        height: 96,
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10), border: Border.all(color: AppColors.line)),
        clipBehavior: Clip.antiAlias,
        child: file == null
            ? Column(mainAxisAlignment: MainAxisAlignment.center, children: [const Icon(Icons.badge_rounded, color: AppColors.gold), const SizedBox(height: 4), Text(tr(label), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)), Text(tr('Clear photo or scan.'), style: const TextStyle(fontSize: 10.5, color: AppColors.muted))])
            : Stack(fit: StackFit.expand, children: [Image.memory(file.bytes, fit: BoxFit.cover), PositionedDirectional(end: 4, top: 4, child: InkWell(onTap: () => onPicked(null), child: Container(decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle), child: const Icon(Icons.close_rounded, size: 18, color: AppColors.red))))]),
      ),
    ));
  }
}

/// After a submission: the profile code, and for visitors the private link the app keeps for them.
class _Submitted extends StatelessWidget {
  const _Submitted({required this.code, this.token});
  final String code;
  final String? token;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.cream,
      appBar: AppBar(title: Text(code)),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Panel(
          child: Column(children: [
            const Icon(Icons.check_circle_rounded, color: AppColors.green, size: 56),
            const SizedBox(height: 10),
            Text(tr('Profile $code received'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Tx(tr('Our team will review it shortly.'), textAlign: TextAlign.center, style: const TextStyle(color: AppColors.muted)),
            if (token != null) ...[
              const SizedBox(height: 14),
              Tx(tr('Keep this page’s link private: it is how you view, edit and download this profile. We have also emailed it to you.'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, height: 1.5)),
            ],
            const SizedBox(height: 18),
            AppButton('View my profile', expand: true, onPressed: () => Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => token != null ? ManageScreen(token: token!) : MyProfileScreen(code: code)))),
            if (token != null && !app.signedIn) ...[
              const SizedBox(height: 10),
              AppButton('Create account', tone: Tone.outline, expand: true, onPressed: () => push(context, RegisterScreen(claim: token))),
              const SizedBox(height: 6),
              Tx(tr('Create an account from here and this profile is added to it automatically.'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
            ],
          ]),
        ),
      ]),
    );
  }
}
