import 'dart:async';
import 'dart:convert';

import 'package:ebalistyka/l10n/app_localizations.dart';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ebalistyka/core/providers/reticle_provider.dart';
import 'package:ebalistyka/core/reticle/reticle_file.dart';
import 'package:ebalistyka/core/reticle/user_reticles.dart';
import 'package:ebalistyka/shared/helpers/is_mobile.dart';
import 'package:ebalistyka/shared/icons_definitions.dart';
import 'package:ebalistyka/shared/widgets/confirm_dialog.dart';
import 'package:ebalistyka/shared/widgets/snackbars.dart';
import 'svg_asset_picker_screen.dart';

class ReticlePickerScreen extends ConsumerWidget {
  const ReticlePickerScreen({this.currentReticleId, super.key});

  final String? currentReticleId;

  /// Picks a `.reticle` file and stores it as a user reticle.
  Future<void> _import(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context)!;
    try {
      // Android does not know the .reticle MIME type, so the picker cannot
      // filter by extension there; the extension is checked after picking.
      final file = await FilePicker.pickFile(
        type: isAndroid ? FileType.any : FileType.custom,
        allowedExtensions: isAndroid ? null : ['reticle'],
      );
      if (file == null) return;
      final xml = utf8.decode(await file.readAsBytes(), allowMalformed: true);
      await ref
          .read(userReticlesProvider.notifier)
          .import(xml, fileName: file.name);
    } on ReticleFormatException catch (e) {
      debugPrint('Reticle import failed: $e');
      if (!context.mounted) return;
      showFeedback(context, l10n.reticleImportFailed, isError: true);
    } catch (e) {
      debugPrint('Reticle import failed: $e');
      if (!context.mounted) return;
      showFeedback(context, e.toString(), isError: true);
    }
  }

  /// Offers to remove an imported reticle. Built-in ones are left alone.
  Future<void> _remove(BuildContext context, WidgetRef ref, String id) async {
    final imported = ref.read(userReticlesProvider).value ?? const {};
    if (!imported.containsKey(id)) return;
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showConfirmDialog(
      context,
      title: l10n.remove,
      content: id,
      confirmLabel: l10n.removeAction,
      isDestructive: true,
    );
    if (!confirmed) return;
    await ref.read(userReticlesProvider.notifier).remove(id);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;

    return SvgAssetPickerScreen(
      title: l10n.selectReticle,
      defaultId: defaultReticleId,
      currentId: currentReticleId,
      watchList: (ref) => ref.watch(reticleListProvider),
      watchSvg: (ref, id) => ref.watch(reticleSvgProvider(id)),
      actions: [
        IconButton(
          tooltip: l10n.importReticle,
          icon: const Icon(IconDef.import),
          onPressed: () => unawaited(_import(context, ref)),
        ),
      ],
      onLongPress: (id) => unawaited(_remove(context, ref, id)),
    );
  }
}
