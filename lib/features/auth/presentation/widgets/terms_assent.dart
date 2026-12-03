import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../profile/presentation/screens/terms_screen.dart';

/// What signing in or creating an account agrees to, with each document one
/// tap away, and the rule that abusive content and users are not tolerated.
/// Shown before anyone can sign in, comment, review or message.
class TermsAssent extends StatelessWidget {
  const TermsAssent({super.key, required this.lead});

  /// How the sentence opens: "By signing in", "By creating an account".
  final String lead;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(color: AppColors.mutedForeground);
    Widget link(String docId, String label) => InkWell(
      onTap: () => openPolicy(context, policyById(docId)),
      child: Text(
        label,
        style: style?.copyWith(
          color: AppColors.foreground,
          fontWeight: FontWeight.w600,
          decoration: TextDecoration.underline,
        ),
      ),
    );
    return Column(
      key: const Key('terms-assent'),
      children: [
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('$lead you agree to the ', style: style),
            link('CUST-01', 'Customer Terms'),
            Text(' and ', style: style),
            link('PRIV-01', 'Privacy Policy'),
            Text('.', style: style),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'There is no tolerance for objectionable content or abusive '
          'users. Anyone can be reported or blocked, and our team acts on '
          'reports within 24 hours.',
          textAlign: TextAlign.center,
          style: style,
        ),
      ],
    );
  }
}
