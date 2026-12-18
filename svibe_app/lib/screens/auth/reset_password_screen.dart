import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';
import '../../widgets/pink_blob.dart';

class ResetPasswordScreen extends StatefulWidget {
  final String oobCode;
  const ResetPasswordScreen({super.key, this.oobCode = ''});

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final _passCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _obscure1 = true;
  bool _obscure2 = true;
  bool _loading = false;
  bool _success = false;
  String? _error;

  @override
  void dispose() {
    _passCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_passCtrl.text.length < 6) {
      setState(() => _error = 'Password must be at least 6 characters');
      return;
    }
    if (_passCtrl.text != _confirmCtrl.text) {
      setState(() => _error = 'Passwords do not match');
      return;
    }
    setState(() { _loading = true; _error = null; });
    try {
      await FirebaseAuth.instance.confirmPasswordReset(
        code: widget.oobCode,
        newPassword: _passCtrl.text.trim(),
      );
      setState(() { _success = true; _loading = false; });
    } on FirebaseAuthException catch (e) {
      setState(() { _error = e.message; _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: SvibeColors.ink,
      body: Stack(
        children: [
          Positioned.fill(child: CustomPaint(painter: PinkBlobPainter())),
          SafeArea(
            child: Column(
              children: [
                const SizedBox(height: 40),
                Text('S V I B E',
                    style: GoogleFonts.poppins(color: SvibeColors.white, fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: 6)),
                const SizedBox(height: 24),
                Expanded(
                  child: Container(
                    width: double.infinity,
                    decoration: const BoxDecoration(
                      color: SvibeColors.white,
                      borderRadius: BorderRadius.vertical(top: Radius.circular(SvibeRadius.sheet)),
                    ),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
                      child: _success ? _buildSuccess() : _buildForm(),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Reset password', style: GoogleFonts.poppins(color: SvibeColors.ink, fontSize: 24, fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Text('Create a new password for your account.',
            style: GoogleFonts.poppins(color: SvibeColors.textSecondary, fontSize: 13)),
        const SizedBox(height: 24),
        Text('New password', style: GoogleFonts.poppins(color: SvibeColors.ink, fontSize: 13, fontWeight: FontWeight.w500)),
        const SizedBox(height: 6),
        TextField(
          controller: _passCtrl,
          obscureText: _obscure1,
          decoration: InputDecoration(
            hintText: 'Enter new password',
            suffixIcon: IconButton(
              icon: Icon(_obscure1 ? Icons.visibility_off : Icons.visibility, color: SvibeColors.textSecondary),
              onPressed: () => setState(() => _obscure1 = !_obscure1),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text('Confirm password', style: GoogleFonts.poppins(color: SvibeColors.ink, fontSize: 13, fontWeight: FontWeight.w500)),
        const SizedBox(height: 6),
        TextField(
          controller: _confirmCtrl,
          obscureText: _obscure2,
          decoration: InputDecoration(
            hintText: 'Confirm new password',
            suffixIcon: IconButton(
              icon: Icon(_obscure2 ? Icons.visibility_off : Icons.visibility, color: SvibeColors.textSecondary),
              onPressed: () => setState(() => _obscure2 = !_obscure2),
            ),
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!, style: const TextStyle(color: Colors.red, fontSize: 13)),
        ],
        const SizedBox(height: 24),
        SizedBox(
          width: double.infinity,
          height: 59,
          child: ElevatedButton(
            onPressed: _loading ? null : _submit,
            style: ElevatedButton.styleFrom(
              backgroundColor: SvibeColors.pink,
              foregroundColor: SvibeColors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(SvibeRadius.button)),
            ),
            child: _loading
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: SvibeColors.white))
                : Text('Reset password', style: GoogleFonts.poppins(fontSize: 15, fontWeight: FontWeight.w600)),
          ),
        ),
      ],
    );
  }

  Widget _buildSuccess() {
    return Column(
      children: [
        const SizedBox(height: 40),
        Container(
          width: 80,
          height: 80,
          decoration: BoxDecoration(color: SvibeColors.pinkLight, shape: BoxShape.circle),
          child: const Icon(Icons.check, color: SvibeColors.pink, size: 40),
        ),
        const SizedBox(height: 24),
        Text('Password Reset!', style: GoogleFonts.poppins(color: SvibeColors.ink, fontSize: 24, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Text('Your password has been reset successfully.',
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(color: SvibeColors.textSecondary, fontSize: 13)),
        const SizedBox(height: 32),
        SizedBox(
          width: double.infinity,
          height: 59,
          child: ElevatedButton(
            onPressed: () => context.go('/login'),
            child: Text('Back to login', style: GoogleFonts.poppins(fontSize: 15, fontWeight: FontWeight.w600)),
          ),
        ),
      ],
    );
  }
}
