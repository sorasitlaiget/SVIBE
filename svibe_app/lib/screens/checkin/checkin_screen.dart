import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';

class CheckinScreen extends StatefulWidget {
  final bool isAddLook;
  const CheckinScreen({super.key, this.isAddLook = false});

  @override
  State<CheckinScreen> createState() => _CheckinScreenState();
}

class _CheckinScreenState extends State<CheckinScreen> {
  int _step = 0; // 0=where, 1=vibe, 2=practical
  String? _selectedWhere;
  String? _selectedVibe;
  final Set<String> _selectedNeeds = {};

  static const _whereOptions = [
    {'key': 'office', 'label': 'Office & Meetings', 'sub': 'Neat · Credible'},
    {'key': 'campus', 'label': 'Class / Campus', 'sub': 'Smart · Comfy'},
    {'key': 'mall', 'label': 'Mall & Shopping', 'sub': 'Comfy · Put-together'},
    {'key': 'errands', 'label': 'Active & Errands', 'sub': 'Light · Moves easy'},
    {'key': 'date', 'label': 'Date Night & Dinner', 'sub': 'Sharp · Charming'},
    {'key': 'party', 'label': 'Party & Events', 'sub': 'Dressy · Standout'},
  ];

  static const _vibeOptions = [
    {'key': 'effortless', 'label': 'Effortless & Cozy', 'sub': 'Relaxed · Soft'},
    {'key': 'sharp', 'label': 'Sharp & Polished', 'sub': 'Tailored · Clean'},
    {'key': 'minimal', 'label': 'Minimalist & Clean', 'sub': 'Neutral · Calm'},
    {'key': 'trendy', 'label': 'Trendy & Expressive', 'sub': 'Loud · New'},
  ];

  static const _needOptions = [
    {'key': 'ac_indoors', 'label': 'Heavy AC Indoors', 'sub': 'Add a layer'},
    {'key': 'walking', 'label': 'Lots of Walking', 'sub': 'Comfy shoes'},
    {'key': 'outdoor_sun', 'label': 'Outdoor Sun & Heat', 'sub': 'Light · Breathable'},
    {'key': 'rainy', 'label': 'Rainy / Humid', 'sub': 'No long hems'},
  ];

  void _next() {
    if (_step < 2) {
      setState(() => _step++);
    } else {
      context.push('/styling-loading', extra: {
        'where': _selectedWhere,
        'vibe': _selectedVibe,
        'needs': _selectedNeeds.toList(),
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: SvibeColors.ink,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: () {
                      if (_step > 0) {
                        setState(() => _step--);
                      } else {
                        context.pop();
                      }
                    },
                    child: const Icon(Icons.arrow_back, color: SvibeColors.white),
                  ),
                  const Spacer(),
                  Text('${_step + 1} / 3', style: GoogleFonts.poppins(color: SvibeColors.textSecondary, fontSize: 14)),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
              child: Row(
                children: List.generate(3, (i) => Expanded(
                  child: Container(
                    height: 3,
                    margin: EdgeInsets.only(right: i < 2 ? 4 : 0),
                    decoration: BoxDecoration(
                      color: i <= _step ? SvibeColors.pink : SvibeColors.textSecondary.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                )),
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(color: SvibeColors.pink, borderRadius: BorderRadius.circular(6)),
                  child: Text(widget.isAddLook ? 'ADD A LOOK' : 'DAILY CHECK-IN',
                      style: GoogleFonts.poppins(color: SvibeColors.white, fontSize: 10, fontWeight: FontWeight.w600, letterSpacing: 1)),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  _step == 0
                      ? 'Where are you off to\ntoday?'
                      : _step == 1
                          ? 'What vibe are you\naiming for?'
                          : 'Any practical needs\nfor today?',
                  style: GoogleFonts.poppins(color: SvibeColors.white, fontSize: 22, fontWeight: FontWeight.w700),
                ),
              ),
            ),
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  _step == 0
                      ? 'Pick the main destination'
                      : _step == 1
                          ? 'How do you want to feel?'
                          : 'Select all that apply',
                  style: GoogleFonts.poppins(color: SvibeColors.textSecondary, fontSize: 13),
                ),
              ),
            ),
            const SizedBox(height: 24),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: _step == 0
                    ? _buildWhere()
                    : _step == 1
                        ? _buildVibe()
                        : _buildNeeds(),
              ),
            ),
            if (_step == 2)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                child: SizedBox(
                  width: double.infinity,
                  height: 59,
                  child: ElevatedButton(
                    onPressed: _next,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: SvibeColors.pink,
                      foregroundColor: SvibeColors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(SvibeRadius.button)),
                    ),
                    child: Text(widget.isAddLook ? 'Style my next look' : 'Get my outfit',
                        style: GoogleFonts.poppins(fontSize: 15, fontWeight: FontWeight.w600)),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildWhere() {
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: _whereOptions.map((opt) {
        final isSelected = _selectedWhere == opt['key'];
        return GestureDetector(
          onTap: () {
            setState(() => _selectedWhere = opt['key'] as String);
            Future.delayed(const Duration(milliseconds: 300), _next);
          },
          child: _checkinCard(opt['label'] as String, opt['sub'] as String, isSelected),
        );
      }).toList(),
    );
  }

  Widget _buildVibe() {
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: _vibeOptions.map((opt) {
        final isSelected = _selectedVibe == opt['key'];
        return GestureDetector(
          onTap: () {
            setState(() => _selectedVibe = opt['key'] as String);
            Future.delayed(const Duration(milliseconds: 300), _next);
          },
          child: _checkinCard(opt['label'] as String, opt['sub'] as String, isSelected),
        );
      }).toList(),
    );
  }

  Widget _buildNeeds() {
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: _needOptions.map((opt) {
        final isSelected = _selectedNeeds.contains(opt['key']);
        return GestureDetector(
          onTap: () => setState(() {
            if (isSelected) {
              _selectedNeeds.remove(opt['key']);
            } else {
              _selectedNeeds.add(opt['key'] as String);
            }
          }),
          child: _checkinCard(opt['label'] as String, opt['sub'] as String, isSelected),
        );
      }).toList(),
    );
  }

  Widget _checkinCard(String title, String sub, bool isSelected) {
    return Container(
      width: (MediaQuery.of(context).size.width - 60) / 2,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: isSelected ? SvibeColors.pinkLight : SvibeColors.white,
        border: Border.all(color: isSelected ? SvibeColors.pink : SvibeColors.border, width: isSelected ? 2 : 1),
        borderRadius: BorderRadius.circular(SvibeRadius.card),
      ),
      child: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: double.infinity,
                height: 80,
                decoration: BoxDecoration(
                  color: SvibeColors.productBg,
                  borderRadius: BorderRadius.circular(SvibeRadius.image),
                ),
                child: const Icon(Icons.image, color: SvibeColors.textSecondary, size: 28),
              ),
              const SizedBox(height: 8),
              Text(title, style: GoogleFonts.poppins(color: SvibeColors.ink, fontSize: 12, fontWeight: FontWeight.w600)),
              Text(sub, style: GoogleFonts.poppins(color: SvibeColors.textSecondary, fontSize: 10)),
            ],
          ),
          if (isSelected)
            Positioned(
              top: 4,
              right: 4,
              child: Container(
                width: 24,
                height: 24,
                decoration: const BoxDecoration(color: SvibeColors.pink, shape: BoxShape.circle),
                child: const Icon(Icons.check, color: SvibeColors.white, size: 16),
              ),
            ),
        ],
      ),
    );
  }
}
