import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/theme.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/pink_blob.dart';

class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _emailController = TextEditingController();
  bool _loading = false;
  bool _sent = false;
  String? _error;

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _sendResetLink() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final auth = ref.read(authServiceProvider);
      await auth.resetPassword(_emailController.text.trim());
      setState(() => _sent = true);
    } on Exception catch (e) {
      setState(() => _error = e.toString().replaceAll('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: SvibeColors.ink,
      body: PinkBlobBackground(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.only(left: 8, top: 8),
                child: IconButton(
                  icon: const Icon(Icons.arrow_back,
                      color: SvibeColors.white),
                  onPressed: () => context.pop(),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // White bottom sheet
            Expanded(
              child: Container(
                width: double.infinity,
                decoration: const BoxDecoration(
                  color: SvibeColors.white,
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(SvibeRadius.sheet),
                    topRight: Radius.circular(SvibeRadius.sheet),
                  ),
                ),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(30, 32, 30, 32),
                  child: !_sent ? _buildForm() : _buildSentState(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Forgot\npassword',
          style: GoogleFonts.poppins(
            fontSize: 30,
            fontWeight: FontWeight.w700,
            color: SvibeColors.ink,
            height: 1.1,
          ),
        ),
        const SizedBox(height: 24),

        _label('Email'),
        const SizedBox(height: 6),
        TextField(
          controller: _emailController,
          keyboardType: TextInputType.emailAddress,
          style: GoogleFonts.poppins(color: SvibeColors.ink, fontSize: 14),
          decoration: InputDecoration(
            hintText: 'Enter your email address',
            hintStyle: GoogleFonts.poppins(
                color: SvibeColors.textSecondary, fontSize: 14),
            filled: true,
            fillColor: SvibeColors.white,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(SvibeRadius.input),
              borderSide: const BorderSide(color: SvibeColors.border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(SvibeRadius.input),
              borderSide: const BorderSide(color: SvibeColors.border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(SvibeRadius.input),
              borderSide: const BorderSide(color: SvibeColors.pink),
            ),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'We will email you a link to reset your password.',
          style: GoogleFonts.poppins(
              color: SvibeColors.textSecondary, fontSize: 13),
        ),

        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              _error!,
              style: GoogleFonts.poppins(
                  color: SvibeColors.pink, fontSize: 13),
            ),
          ),

        const SizedBox(height: 24),
        SizedBox(
          width: double.infinity,
          height: 59,
          child: ElevatedButton(
            onPressed: _loading ? null : _sendResetLink,
            style: ElevatedButton.styleFrom(
              backgroundColor: SvibeColors.ink,
              foregroundColor: SvibeColors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius:
                    BorderRadius.circular(SvibeRadius.button),
              ),
            ),
            child: _loading
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      color: SvibeColors.white,
                      strokeWidth: 2,
                    ),
                  )
                : Text(
                    'Send reset link',
                    style: GoogleFonts.poppins(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _buildSentState() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 20),
        Center(
          child: Icon(
            Icons.mail_outline_rounded,
            size: 72,
            color: SvibeColors.ink.withValues(alpha: 0.15),
          ),
        ),
        const SizedBox(height: 24),
        Text(
          'Check\nyour email',
          style: GoogleFonts.poppins(
            fontSize: 30,
            fontWeight: FontWeight.w700,
            color: SvibeColors.ink,
            height: 1.1,
          ),
        ),
        const SizedBox(height: 14),
        Text(
          'We sent a link to your email.\nOpen it to set a new password.',
          style: GoogleFonts.poppins(
              color: SvibeColors.textSecondary, fontSize: 14),
        ),
        const SizedBox(height: 10),
        GestureDetector(
          onTap: () => setState(() => _sent = false),
          child: Text(
            'Didn\'t get the email? Resend link',
            style: GoogleFonts.poppins(
              color: SvibeColors.textSecondary,
              fontSize: 13,
              decoration: TextDecoration.underline,
            ),
          ),
        ),
        const SizedBox(height: 28),
        SizedBox(
          width: double.infinity,
          height: 59,
          child: ElevatedButton(
            onPressed: () => context.go('/login'),
            style: ElevatedButton.styleFrom(
              backgroundColor: SvibeColors.ink,
              foregroundColor: SvibeColors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius:
                    BorderRadius.circular(SvibeRadius.button),
              ),
            ),
            child: Text(
              'Open email app',
              style: GoogleFonts.poppins(
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _label(String text) {
    return Text(
      text,
      style: GoogleFonts.poppins(
        color: SvibeColors.ink,
        fontSize: 13,
        fontWeight: FontWeight.w600,
      ),
    );
  }
}
