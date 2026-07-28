import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/app_state.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../utils/theme.dart';
import '../widgets/flexi_error_ui.dart';
import '../utils/auth_error_mapper.dart';
import '../services/telemetry_service.dart';
import '../services/auth_service.dart';
import '../utils/error_mapper.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({Key? key}) : super(key: key);

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _fullNameController = TextEditingController();
  final _usernameController = TextEditingController();
  bool _isSignUp = false;
  bool _loading = false;
  bool _obscurePassword = true;

  Future<void> _handleForgotPassword() async {
    final email = _emailController.text.trim();
    if (email.isEmpty) {
      FlexiUI.showErrorSnackBar(context, message: 'Please enter your email in the email field first.');
      return;
    }

    setState(() => _loading = true);
    try {
      await Supabase.instance.client.auth.resetPasswordForEmail(
        email,
        redirectTo: 'flexitrack://reset-password',
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Password reset link sent to $email!'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } on AuthException catch (e) {
      if (mounted) {
        final friendlyMessage = AuthErrorMapper.mapAuthException(e);
        FlexiUI.showErrorSnackBar(context, message: friendlyMessage);
      }
    } catch (e) {
      if (mounted) {
        FlexiUI.showErrorSnackBar(context, message: ErrorMapper.map(e));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _fullNameController.dispose();
    _usernameController.dispose();
    super.dispose();
  }

  Future<void> _handleAuth() async {
    // 1. UX: Dismiss keyboard
    FocusScope.of(context).unfocus();
    
    if (_emailController.text.trim().isEmpty || _passwordController.text.trim().isEmpty) {
      FlexiUI.showErrorSnackBar(context, message: 'Please enter both email and password.');
      return;
    }

    setState(() => _loading = true);

    try {
      if (_isSignUp) {
        if (_usernameController.text.trim().isEmpty || _fullNameController.text.trim().isEmpty) {
          FlexiUI.showErrorSnackBar(context, message: 'Please provide both Full Name and Username.');
          setState(() => _loading = false);
          return;
        }

        // Sign Up
        final response = await Supabase.instance.client.auth.signUp(
          email: _emailController.text.trim(),
          password: _passwordController.text.trim(),
          data: {
            'username': _usernameController.text.trim(),
            'full_name': _fullNameController.text.trim(),
            'email': _emailController.text.trim(),
          },
        );
        
        if (response.user != null) {
           await TelemetryService().logEvent('sign_up_success');
           if (!mounted) return;
           ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Account created! Please check your email for verification before signing in.'),
              backgroundColor: Colors.green,
            ),
          );
           setState(() => _isSignUp = false);
        }
      } else {
        // Sign In
        final response = await Supabase.instance.client.auth.signInWithPassword(
          email: _emailController.text.trim(),
          password: _passwordController.text.trim(),
        );
        
        await TelemetryService().logEvent('sign_in_success');
        if (mounted && response.user != null) {
          final appState = Provider.of<AppState>(context, listen: false);
          await appState.checkAndPromptLocalDataSync(context, response.user!.id);
          if (mounted) {
            Navigator.pop(context);
          }
        }
      }
    } on AuthException catch (e) {
      if (mounted) {
        final friendlyMessage = AuthErrorMapper.mapAuthException(e);
        FlexiUI.showErrorSnackBar(context, message: friendlyMessage);
      }
    } catch (e) {
      if (mounted) {
        FlexiUI.showErrorSnackBar(context, message: ErrorMapper.map(e));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _showComingSoon() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Social login coming soon!')),
    );
  }

  Future<void> _handleGoogleSignIn() async {
    setState(() => _loading = true);
    try {
      await AuthService.instance.signInWithGoogle();
      await TelemetryService().logEvent('google_sign_in_success');
      if (mounted) {
        Navigator.pop(context); // Close login and return to previous
      }
    } catch (e) {
      if (mounted) {
        FlexiUI.showErrorSnackBar(context, message: ErrorMapper.map(e));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 20.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 20),
              _buildLogo(colors, isDark),
              const SizedBox(height: 32),
              _buildHeader(isDark),
              const SizedBox(height: 40),

              // Social Buttons Row
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _socialTile(Icons.apple, _showComingSoon, colors, isDark),
                  _socialTile(Icons.g_mobiledata, _handleGoogleSignIn, colors, isDark),
                  _socialTile(Icons.alternate_email, _showComingSoon, colors, isDark),
                ],
              ),

              const SizedBox(height: 32),
              _buildDivider(isDark),
              const SizedBox(height: 32),

              // Form
              if (_isSignUp) ...[
                _textFieldLabel('FULL NAME', isDark),
                _buildTextField(_fullNameController, 'Alex Sterling', Icons.person_outline, colors, isDark),
                const SizedBox(height: 20),
                _textFieldLabel('USERNAME', isDark),
                _buildTextField(_usernameController, '@tracker_pro', Icons.alternate_email, colors, isDark),
                const SizedBox(height: 20),
              ],
              _textFieldLabel('EMAIL ADDRESS', isDark),
              _buildTextField(_emailController, 'user@flexitrack.io', Icons.email_outlined, colors, isDark),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _textFieldLabel('PASSWORD', isDark),
                  if (!_isSignUp)
                    GestureDetector(
                      onTap: _handleForgotPassword,
                      child: Text(
                        'Forgot?',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: colors.primary,
                        ),
                      ),
                    ),
                ],
              ),
              _buildTextField(
                _passwordController, 
                '••••••••', 
                Icons.lock_outline, 
                colors, 
                isDark, 
                obscure: _obscurePassword,
                hasObscureToggle: true,
                onObscureToggle: () => setState(() => _obscurePassword = !_obscurePassword),
              ),

              const SizedBox(height: 32),
              _buildSubmitButton(colors),
              
              const SizedBox(height: 24),
              Center(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      _isSignUp ? 'Already have an account? ' : 'Don\'t have an account? ',
                      style: TextStyle(color: Colors.grey[isDark ? 400 : 700]),
                    ),
                    GestureDetector(
                      onTap: () => setState(() => _isSignUp = !_isSignUp),
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 300),
                        child: Text(
                          _isSignUp ? 'Sign In' : 'Sign Up',
                          key: ValueKey<bool>(_isSignUp),
                          style: TextStyle(
                            color: colors.primary,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 60),
              _buildFooter(isDark),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLogo(AppThemeColors colors, bool isDark) {
    return Center(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Image.asset(
          'assets/icons/icon.png',
          width: 72,
          height: 72,
          fit: BoxFit.cover,
        ),
      ),
    );
  }

  Widget _buildHeader(bool isDark) {
    return Column(
      children: [
        Text(
          _isSignUp ? 'Create Your Profile' : 'Welcome Back',
          style: const TextStyle(
            fontSize: 32,
            fontWeight: FontWeight.w900,
            letterSpacing: -0.5,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        Text(
          _isSignUp 
            ? 'TRACK HABITS, REVEAL PATTERNS, GROW DAILY.' 
            : 'ACCESS YOUR FLEXITRACK ECOSYSTEM',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: Colors.grey[isDark ? 500 : 600],
            letterSpacing: 0.5,
          ),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  Widget _socialTile(IconData icon, VoidCallback onTap, AppThemeColors colors, bool isDark) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: (MediaQuery.of(context).size.width - 72) / 3,
        height: 56,
        decoration: BoxDecoration(
          color: isDark ? colors.surfaceContainerLow : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.grey[isDark ? 800 : 200]!),
        ),
        child: Icon(icon, size: 28, color: isDark ? Colors.white : Colors.black87),
      ),
    );
  }

  Widget _buildDivider(bool isDark) {
    return Row(
      children: [
        const Expanded(child: Divider()),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            'OR USE EMAIL',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.bold,
              color: Colors.grey[500],
              letterSpacing: 1.0,
            ),
          ),
        ),
        const Expanded(child: Divider()),
      ],
    );
  }

  Widget _textFieldLabel(String text, bool isDark) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8.0, left: 4),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w900,
          color: Colors.grey[isDark ? 500 : 600],
          letterSpacing: 0.5,
        ),
      ),
    );
  }

  Widget _buildTextField(
    TextEditingController controller,
    String hint,
    IconData icon,
    AppThemeColors colors,
    bool isDark, {
    bool obscure = false,
    bool hasObscureToggle = false,
    VoidCallback? onObscureToggle,
  }) {
    return TextField(
      controller: controller,
      obscureText: obscure,
      style: const TextStyle(fontWeight: FontWeight.w600),
      decoration: InputDecoration(
        hintText: hint,
        prefixIcon: Icon(icon, color: colors.primary.withValues(alpha: 0.7), size: 20),
        suffixIcon: hasObscureToggle
            ? IconButton(
                icon: Icon(
                  obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                  size: 18,
                  color: Colors.grey[isDark ? 600 : 400],
                ),
                onPressed: onObscureToggle,
              )
            : null,
        filled: true,
        fillColor: isDark ? colors.surfaceContainerLow.withValues(alpha: 0.5) : Colors.grey[50],
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        hintStyle: TextStyle(color: Colors.grey[isDark ? 600 : 300], fontSize: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.grey[isDark ? 800 : 200]!),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.grey[isDark ? 800 : 200]!),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colors.primary, width: 1.5),
        ),
      ),
    );
  }

  Widget _buildSubmitButton(AppThemeColors colors) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: colors.primary.withValues(alpha: 0.3),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ElevatedButton(
        onPressed: _loading ? null : _handleAuth,
        style: ElevatedButton.styleFrom(
          backgroundColor: colors.primary,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 18),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          elevation: 0,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (_loading)
              const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
            else ...[
              Text(
                _isSignUp ? 'Become a Member' : 'Sign In',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.arrow_forward, size: 18),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildFooter(bool isDark) {
    return Column(
      children: [
        Text(
          '© 2026 FLEXITRACK • KITECH PERFORMANCE ENGINE',
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w900,
            color: Colors.grey[isDark ? 700 : 300],
            letterSpacing: 1.0,
          ),
          textAlign: TextAlign.center,
        ),
        if (_isSignUp) ...[
          const SizedBox(height: 12),
          GestureDetector(
            onTap: () async {
              final url = Uri.parse('https://kianrasti.github.io/FlexiTrackTerms_Privacy/');
              if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Could not open Terms & Privacy Policy.')),
                  );
                }
              }
            },
            child: Text(
              'BY JOINING, YOU AGREE TO OUR TERMS AND PRIVACY POLICY',
              style: TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.bold,
                color: Colors.grey[isDark ? 600 : 400],
                decoration: TextDecoration.underline,
                letterSpacing: 0.5,
              ),
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ],
    );
  }
}
