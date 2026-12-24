import 'package:material_ui/material_ui.dart';

import 'package:prisva_app/core/theme/prisva_tokens.dart';

/// Shared iPhone-style floating glass feedback toast helper.
class PrisvaToast {
  static void show(
    BuildContext context,
    String message, {
    IconData icon = Icons.check_circle_outline_rounded,
    bool isError = false,
  }) {
    if (!context.mounted) return;
    final tokens = context.tokens;
    showWithMessenger(
      ScaffoldMessenger.maybeOf(context),
      tokens: tokens,
      message: message,
      icon: icon,
      isError: isError,
    );
  }

  static void showWithMessenger(
    ScaffoldMessengerState? messenger, {
    required PrisvaTokens tokens,
    required String message,
    IconData icon = Icons.check_circle_outline_rounded,
    bool isError = false,
  }) {
    if (messenger == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(milliseconds: 2200),
          dismissDirection: DismissDirection.horizontal,
          behavior: SnackBarBehavior.floating,
          elevation: 0,
          backgroundColor: tokens.surfaceElevated,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(tokens.radiusPill),
            side: BorderSide(color: tokens.borderHairline),
          ),
          margin: EdgeInsets.fromLTRB(
            tokens.gutterLg,
            0,
            tokens.gutterLg,
            tokens.gutterLg,
          ),
          content: Row(
            children: [
              Icon(
                icon,
                size: 18,
                color: isError ? tokens.danger : tokens.accentPrimary,
              ),
              SizedBox(width: tokens.gutterSm),
              Expanded(
                child: Text(
                  message,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: tokens.metaLabel.copyWith(color: tokens.textPrimary),
                ),
              ),
            ],
          ),
        ),
      );
  }
}
