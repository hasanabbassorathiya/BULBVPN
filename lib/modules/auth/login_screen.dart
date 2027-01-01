import 'package:bulbvpn/core/theme/app_text_styles.dart';
import 'package:bulbvpn/core/theme/simple_colors.dart';
import 'package:bulbvpn/modules/auth/auth_provider.dart';
import 'package:bulbvpn/shared/simple/simple_header.dart';
import 'package:bulbvpn/shared/simple/simple_key.dart';
import 'package:bulbvpn/shared/simple/simple_note.dart';
import 'package:bulbvpn/shared/simple/simple_section.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Account screen: email/password sign-in and sign-up through Supabase Auth.
///
/// When the build has no Supabase URL/key the screen explains that instead of
/// showing dead fields. Signing in links the RevenueCat app user ID to the
/// Supabase user ID, so Premium follows the account across devices.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

enum _AuthMode { signIn, signUp }

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final TextEditingController _email = TextEditingController();
  final TextEditingController _password = TextEditingController();
  _AuthMode _mode = _AuthMode.signIn;
  bool _busy = false;
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final notifier = ref.read(authProvider.notifier);
    final error = _mode == _AuthMode.signIn
        ? await notifier.signIn(email: _email.text, password: _password.text)
        : await notifier.signUp(email: _email.text, password: _password.text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
    });
    if (error == null && ref.read(authProvider).isSignedIn) {
      _password.clear();
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text('Signed in. Premium will sync with this account.'),
            ),
          );
      }
    }
  }

  Future<void> _forgotPassword() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await ref
        .read(authProvider.notifier)
        .sendPasswordReset(_email.text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  Future<void> _signOut() async {
    if (_busy) return;
    setState(() => _busy = true);
    await ref.read(authProvider.notifier).signOut();
    if (!mounted) return;
    setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.simple;
    final auth = ref.watch(authProvider);
    final note = auth.isSignedIn
        ? 'Signed in'
        : (auth.isConfigured ? 'Sync Premium and referrals' : 'Not configured');

    return Scaffold(
      backgroundColor: s.background,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SimpleHeader(
              title: 'Account',
              note: note,
              onBack: () => Navigator.of(context).maybePop(),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 60),
                children: [
                  if (auth.isRestoring)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 40),
                      child: Center(
                        child: SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                    )
                  else if (!auth.isConfigured)
                    _notConfigured(s)
                  else if (auth.isSignedIn)
                    _signedIn(s, auth)
                  else
                    _form(s, auth),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _notConfigured(SimpleColors s) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SimpleSection(
          title: 'Accounts',
          note: 'Sign-in is not live in this build',
        ),
        const SizedBox(height: 10),
        SimpleNote(
          text:
              'The VPN and Premium work without an account. To turn on '
              'sign-in, purchase sync and referral codes, add SUPABASE_URL and '
              'SUPABASE_ANON_KEY to .env or pass them with --dart-define.',
        ),
      ],
    );
  }

  Widget _signedIn(SimpleColors s, AuthState auth) {
    final email = auth.user?.email ?? 'Signed in';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SimpleSection(title: 'Signed in', note: email),
        const SizedBox(height: 12),
        Text(
          'Your Premium purchases and subscriptions are linked to this '
          'account. Sign in on another device with the same email to restore '
          'them.',
          style: AppTextStyles.body(color: s.inkSoft, size: 13.5),
        ),
        if (auth.notice != null) ...[
          const SizedBox(height: 12),
          SimpleNote(text: auth.notice!),
        ],
        const SizedBox(height: 24),
        SimpleKey(
          label: _busy ? 'Signing out…' : 'Sign out',
          busy: _busy,
          onTap: _busy ? null : _signOut,
        ),
      ],
    );
  }

  Widget _form(SimpleColors s, AuthState auth) {
    final signIn = _mode == _AuthMode.signIn;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (auth.notice != null) ...[
          SimpleNote(text: auth.notice!),
          const SizedBox(height: 14),
        ],
        SimpleSection(
          title: signIn ? 'Sign in' : 'Create account',
          note: signIn
              ? 'Use the email linked to your Premium purchase.'
              : 'One account keeps Premium in sync across devices.',
        ),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('auth-email'),
          controller: _email,
          enabled: !_busy,
          keyboardType: TextInputType.emailAddress,
          autocorrect: false,
          enableSuggestions: false,
          textInputAction: TextInputAction.next,
          style: AppTextStyles.body(color: s.ink, size: 15),
          decoration: const InputDecoration(hintText: 'Email'),
          onChanged: (_) {
            if (ref.read(authProvider).notice != null) {
              ref.read(authProvider.notifier).clearNotice();
            }
          },
        ),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('auth-password'),
          controller: _password,
          enabled: !_busy,
          obscureText: _obscure,
          autocorrect: false,
          enableSuggestions: false,
          textInputAction: TextInputAction.done,
          style: AppTextStyles.body(color: s.ink, size: 15),
          decoration: InputDecoration(
            hintText: signIn ? 'Password' : 'Password (6+ characters)',
            suffixIcon: IconButton(
              tooltip: _obscure ? 'Show password' : 'Hide password',
              onPressed: () => setState(() => _obscure = !_obscure),
              icon: Icon(
                _obscure ? Icons.visibility_rounded : Icons.visibility_off_rounded,
                size: 20,
                color: s.inkSoft,
              ),
            ),
          ),
          onSubmitted: (_) => _submit(),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(
            _error!,
            style: AppTextStyles.body(color: s.error, size: 13),
          ),
        ],
        const SizedBox(height: 22),
        Align(
          alignment: Alignment.centerLeft,
          child: SimpleKey(
            label: _busy
                ? (signIn ? 'Signing in…' : 'Creating account…')
                : (signIn ? 'Sign in' : 'Create account'),
            busy: _busy,
            emphasis: true,
            onTap: _busy ? null : _submit,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TextButton(
                onPressed: _busy
                    ? null
                    : () {
                        ref.read(authProvider.notifier).clearNotice();
                        setState(() {
                          _mode = signIn ? _AuthMode.signUp : _AuthMode.signIn;
                          _error = null;
                        });
                      },
                child: Text(
                  signIn ? 'New here? Create an account' : 'Already have an account? Sign in',
                ),
              ),
            ),
          ],
        ),
        if (signIn)
          Center(
            child: TextButton(
              onPressed: _busy ? null : _forgotPassword,
              child: const Text('Forgot password?'),
            ),
          ),
      ],
    );
  }
}
