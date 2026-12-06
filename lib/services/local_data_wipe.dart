import '../ai/chat_controller.dart';
import '../ai/v2_drafts.dart';
import '../widgets/naam_counter.dart';
import 'analytics.dart';
import 'feedback.dart';
import 'gallery_service.dart';
import 'search_history.dart';
import 'storage.dart';
import 'storage_inventory.dart';
import 'support.dart';

/// Wipes on-device user data after a successful [POST /account/delete].
/// App-private storage only; no new permissions.
class LocalDataWipe {
  LocalDataWipe._();

  static Future<void> afterAccountDelete({String? uid}) async {
    try {
      if (uid != null && uid.isNotEmpty) await AiV2DraftStore.I.clearOwner(uid);
    } catch (_) {}
    try {
      SupportService.I.clearLocal();
    } catch (_) {}
    try {
      await ChatController.I.clearAll();
    } catch (_) {}
    try {
      await FeedbackClient.I.clearDraft();
    } catch (_) {}
    try {
      await SearchHistory.clear();
    } catch (_) {}
    try {
      await GalleryService.I.clearAll();
    } catch (_) {}
    try {
      await StorageInventory.clearAll();
    } catch (_) {}
    try {
      await NaamCounter.I.reset();
    } catch (_) {}
    if (Store.I.ready) {
      final root = Store.I.root.path;
      for (final p in [
        Store.I.imagesDir,
        Store.I.galleryDir,
        Store.I.pdfDir,
        '${Store.I.root.path}/pdfs',
        '$root/ebooks',
        '$root/highlighter',
        '$root/chats',
      ]) {
        try {
          await Store.I.wipePath(p);
        } catch (_) {}
      }
      for (final name in [
        'catalog.json',
        'analytics_queue.json',
        'gallery.json',
        'folders.json',
      ]) {
        try {
          await Store.I.wipePath('${Store.I.root.path}/$name', recreate: false);
        } catch (_) {}
      }
    }
    try {
      await Analytics.I.rotateInstallId();
    } catch (_) {}
    try {
      await Store.I.clearAllKeys();
    } catch (_) {}
    try {
      await NaamCounter.I.reset();
    } catch (_) {}
  }
}
