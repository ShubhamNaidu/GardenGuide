import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Shows a yes/no question as a native-looking dialog: a Material dialog on
/// Android, a Cupertino alert on iOS. Returns true only if the user confirmed.
Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  bool destructive = false,
}) async {
  final confirmed = await showAdaptiveDialog<bool>(
    context: context,
    builder: (context) => AlertDialog.adaptive(
      title: Text(title),
      content: Text(message),
      actions: [
        _action(
          context,
          label: 'Cancel',
          onPressed: () => Navigator.of(context).pop(false),
        ),
        _action(
          context,
          label: confirmLabel,
          destructive: destructive,
          onPressed: () => Navigator.of(context).pop(true),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}

Widget _action(
  BuildContext context, {
  required String label,
  required VoidCallback onPressed,
  bool destructive = false,
}) {
  final theme = Theme.of(context);
  return switch (theme.platform) {
    TargetPlatform.iOS || TargetPlatform.macOS => CupertinoDialogAction(
        onPressed: onPressed,
        isDestructiveAction: destructive,
        child: Text(label),
      ),
    _ => TextButton(
        onPressed: onPressed,
        style: destructive
            ? TextButton.styleFrom(foregroundColor: theme.colorScheme.error)
            : null,
        child: Text(label),
      ),
  };
}
