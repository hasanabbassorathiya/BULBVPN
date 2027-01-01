import 'package:bulbvpn/core/theme/app_text_styles.dart';
import 'package:bulbvpn/core/theme/simple_colors.dart';
import 'package:bulbvpn/modules/monetization/paywall_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persisted flag for the one-time trial prompt.
const _trialPromptedKey = 'bulb_trial_prompted';

/// Shows the trial prompt once, right after the first successful connection.
/// The flag is written before the sheet opens, so a dismissed prompt is not
/// shown again on the next session.
Future<void> maybeShowTrialPrompt(BuildContext context) async {
  if (!context.mounted) return;
  final prefs = await SharedPreferences.getInstance();
  if (prefs.getBool(_trialPromptedKey) == true) return;
  await prefs.setBool(_trialPromptedKey, true);
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    builder: (_) => const TrialPromptSheet(),
  );
}

class TrialPromptSheet extends StatelessWidget {
  const TrialPromptSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.simple;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'You are connected.',
              style: AppTextStyles.display(color: s.ink, size: 26),
            ),
            const SizedBox(height: 10),
            Text(
              'Try Premium free for 7 days. Priority relays, every country, '
              'and no ads, ever. Cancel any time.',
              style: AppTextStyles.body(color: s.inkSoft, size: 14),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () {
                final nav = Navigator.of(context);
                nav.pop();
                nav.push(
                  MaterialPageRoute<void>(
                    builder: (_) => const PremiumScreen(),
                  ),
                );
              },
              child: const Text('Start free trial'),
            ),
            const SizedBox(height: 4),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Not now'),
            ),
          ],
        ),
      ),
    );
  }
}
