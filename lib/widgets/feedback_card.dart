import '../util/io.dart';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../services/feedback.dart';
import '../services/feedback_replies.dart';
import '../services/firebase_bridge.dart';
import '../state/toast.dart';
import '../theme/colors.dart';
import 'common.dart';

/// Dashboard feedback form. Uses the system photo picker (no new Android permissions).
class FeedbackDashCard extends StatefulWidget {
  const FeedbackDashCard({super.key, this.client, this.pickImage});
  final FeedbackClient? client;
  final Future<File?> Function()? pickImage;

  @override
  State<FeedbackDashCard> createState() => _FeedbackDashCardState();
}

class _FeedbackDashCardState extends State<FeedbackDashCard> {
  late final FeedbackClient _client = widget.client ?? FeedbackClient.I;
  late final TextEditingController _name;
  late final TextEditingController _message;
  int _rating = 0;
  File? _image;
  String? _imageError;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    final d = _client.loadDraft();
    final prefill = d.name.trim().isNotEmpty ? d.name : _client.prefillName();
    _name = TextEditingController(text: prefill);
    _message = TextEditingController(text: d.message);
    _rating = d.rating;
    if (d.imagePath != null && d.imagePath!.isNotEmpty) {
      final f = File(d.imagePath!);
      if (f.existsSync()) _image = f;
    }
    _name.addListener(_persist);
    _message.addListener(_persist);
    if (FirebaseBridge.I.signedIn) {
      FeedbackReplyService.I.loadHistory();
    }
  }

  @override
  void dispose() {
    _name.removeListener(_persist);
    _message.removeListener(_persist);
    _name.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _persist() async {
    await _client.saveDraft(FeedbackDraft(name: _name.text, message: _message.text, rating: _rating, imagePath: _image?.path));
  }

  Future<void> _pick() async {
    setState(() => _imageError = null);
    try {
      File? file;
      if (widget.pickImage != null) {
        file = await widget.pickImage!();
      } else {
        // System photo picker on modern Android; does not need CAMERA / READ_MEDIA.
        final x = await ImagePicker().pickImage(source: ImageSource.gallery, requestFullMetadata: false);
        if (x != null) file = File(x.path);
      }
      if (file == null) return;
      final bytes = await file.readAsBytes();
      inspectFeedbackImage(name: file.path, bytes: bytes);
      setState(() {
        _image = file;
        _imageError = null;
      });
      await _persist();
    } on FeedbackImageError catch (e) {
      setState(() {
        _image = null;
        _imageError = e.message;
      });
      await _persist();
    } catch (_) {
      setState(() => _imageError = 'फ़ोटो चुनी नहीं जा सकी');
    }
  }

  void _clearImage() {
    setState(() {
      _image = null;
      _imageError = null;
    });
    _persist();
  }

  Future<void> _submit() async {
    if (_sending) return;
    setState(() => _sending = true);
    await _persist();
    final err = await _client.submit(name: _name.text, message: _message.text, rating: _rating, image: _image);
    if (!mounted) return;
    setState(() => _sending = false);
    if (err == null) {
      _name.text = _client.prefillName();
      _message.clear();
      setState(() {
        _rating = 0;
        _image = null;
        _imageError = null;
      });
      Toast.show('धन्यवाद, आपका सुझाव भेज दिया गया है');
    } else {
      Toast.show(err);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: FirebaseBridge.I,
        builder: (context, _) => LookBuilder(
          builder: (context, _) => Container(
            key: const ValueKey('dash-feedback-card'),
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.all(18),
            decoration: themedSurface(BoxDecoration(color: GColors.paper, border: Border.all(color: GColors.creamDark), borderRadius: BorderRadius.circular(14))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                const IconBox(tone: Tone.gold, icon: 'message-circle', size: 44, radius: 12, iconSize: 22),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('सुझाव / प्रतिक्रिया', style: GText.display(size: 20, color: GColors.maroon)),
                    Text('संदेश, रेटिंग और वैकल्पिक नाम/फ़ोटो भेजें', style: GText.sans(size: 13, color: GColors.muted)),
                  ]),
                ),
              ]),
              const SizedBox(height: 14),
              TextField(
                key: const ValueKey('feedback-name'),
                controller: _name,
                textInputAction: TextInputAction.next,
                decoration: _dec('नाम (वैकल्पिक)'),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const ValueKey('feedback-message'),
                controller: _message,
                minLines: 3,
                maxLines: 6,
                decoration: _dec('संदेश'),
              ),
              const SizedBox(height: 12),
              Text('रेटिंग', style: GText.sans(size: 13, weight: FontWeight.w700, color: GColors.brown)),
              const SizedBox(height: 6),
              Row(
                key: const ValueKey('feedback-rating'),
                children: [
                  for (var i = 1; i <= 5; i++)
                    IconButton(
                      key: ValueKey('feedback-star-$i'),
                      tooltip: '$i',
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                      onPressed: () {
                        setState(() => _rating = i);
                        _persist();
                      },
                      icon: Icon(i <= _rating ? Icons.star_rounded : Icons.star_border_rounded, color: GColors.gold, size: 28),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Row(children: [
                Pill(
                  key: const ValueKey('feedback-pick-image'),
                  label: _image == null ? 'फ़ोटो जोड़ें' : 'फ़ोटो बदलें',
                  icon: 'image',
                  onTap: _sending ? null : _pick,
                  minHeight: 42,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  fontSize: 14,
                  weight: FontWeight.w700,
                  iconSize: 16,
                ),
                if (_image != null) ...[
                  const SizedBox(width: 8),
                  Pill(
                    key: const ValueKey('feedback-clear-image'),
                    label: 'हटाएँ',
                    onTap: _sending ? null : _clearImage,
                    minHeight: 42,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    fontSize: 14,
                    weight: FontWeight.w700,
                  ),
                ],
              ]),
              if (_image != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: WebImage.file(_image!, key: const ValueKey('feedback-preview'), height: 120, fit: BoxFit.cover, cacheWidth: 360, cacheHeight: 240, filterQuality: FilterQuality.medium),
                  ),
                ),
              if (_imageError != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(_imageError!, key: const ValueKey('feedback-image-error'), style: GText.sans(size: 13, color: GColors.maroon)),
                ),
              const SizedBox(height: 14),
              Pressable(
                key: const ValueKey('feedback-submit'),
                onTap: _sending ? null : _submit,
                scale: 0.98,
                child: Container(
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(color: GColors.maroon, borderRadius: BorderRadius.circular(12)),
                  child: _sending
                      ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : Text('भेजें', style: GText.sans(size: 16, weight: FontWeight.w800, color: Colors.white)),
                ),
              ),
              ListenableBuilder(
                listenable: Listenable.merge([FirebaseBridge.I, FeedbackReplyService.I]),
                builder: (context, _) {
                  if (!FirebaseBridge.I.signedIn) return const SizedBox.shrink();
                  final svc = FeedbackReplyService.I;
                  final replied = svc.history;
                  if (replied.isEmpty) return const SizedBox.shrink();
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 16),
                      const Divider(color: GColors.creamDark, height: 1),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'मेरे फ़ीडबैक और जवाब',
                              style: GText.sans(size: 14, weight: FontWeight.w700, color: GColors.maroon),
                            ),
                          ),
                          if (svc.unreadReplies > 0)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(color: GColors.maroon, borderRadius: BorderRadius.circular(10)),
                              child: Text(
                                '${svc.unreadReplies} नया',
                                style: GText.sans(size: 11.5, weight: FontWeight.w700, color: Colors.white),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      for (final item in replied.take(10))
                        Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: GColors.cream,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: GColors.creamDark),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(item.message, style: GText.sans(size: 13.5, color: GColors.text)),
                              if (item.hasReply) ...[
                                const SizedBox(height: 6),
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: GColors.gold.withValues(alpha: 0.45)),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text('Admin का जवाब:', style: GText.sans(size: 12, weight: FontWeight.w700, color: GColors.maroon)),
                                      const SizedBox(height: 2),
                                      Text(item.adminReply, style: GText.sans(size: 13.5, color: GColors.text)),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                    ],
                  );
                },
              ),
            ]),
          ),
        ),
      );

  InputDecoration _dec(String hint) => InputDecoration(
        hintText: hint,
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: GColors.creamDark)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: GColors.creamDark)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      );
}
