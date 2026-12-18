import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';
import '../../providers/wardrobe_provider.dart';

class PlanScreen extends ConsumerStatefulWidget {
  const PlanScreen({super.key});

  @override
  ConsumerState<PlanScreen> createState() => _PlanScreenState();
}

class _PlanScreenState extends ConsumerState<PlanScreen> {
  late DateTime _selectedDate;
  static const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  @override
  void initState() {
    super.initState();
    _selectedDate = DateTime.now();
  }

  DateTime get _weekStart {
    final now = _selectedDate;
    return now.subtract(Duration(days: now.weekday - 1));
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return const SizedBox.shrink();

    final service = ref.watch(firestoreServiceProvider);

    return Scaffold(
      backgroundColor: SvibeColors.white,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
              child: Row(
                children: [
                  Text('Plan', style: GoogleFonts.poppins(color: SvibeColors.ink, fontSize: 24, fontWeight: FontWeight.w700)),
                  const Spacer(),
                  Text('${_monthName(_selectedDate.month)} ${_selectedDate.year}',
                      style: GoogleFonts.poppins(color: SvibeColors.textSecondary, fontSize: 13)),
                ],
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 64,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                itemCount: 7,
                itemBuilder: (context, i) {
                  final date = _weekStart.add(Duration(days: i));
                  final selected = date.day == _selectedDate.day &&
                      date.month == _selectedDate.month &&
                      date.year == _selectedDate.year;
                  return GestureDetector(
                    onTap: () => setState(() => _selectedDate = date),
                    child: Container(
                      width: 44,
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      decoration: BoxDecoration(
                        color: selected ? SvibeColors.pink : SvibeColors.chipGrey,
                        borderRadius: BorderRadius.circular(SvibeRadius.image),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(_days[i],
                              style: GoogleFonts.poppins(
                                color: selected ? SvibeColors.white : SvibeColors.textSecondary,
                                fontSize: 10, fontWeight: FontWeight.w500)),
                          const SizedBox(height: 2),
                          Text('${date.day}',
                              style: GoogleFonts.poppins(
                                color: selected ? SvibeColors.white : SvibeColors.ink,
                                fontSize: 16, fontWeight: FontWeight.w700)),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 20),
            Expanded(
              child: StreamBuilder<List<Map<String, dynamic>>>(
                stream: service.watchEvents(user.uid, _selectedDate),
                builder: (context, snap) {
                  if (snap.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator(color: SvibeColors.pink));
                  }
                  final events = snap.data ?? [];
                  if (events.isEmpty) {
                    return Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.calendar_today, color: SvibeColors.textSecondary, size: 48),
                          const SizedBox(height: 12),
                          Text('No events for this day',
                              style: GoogleFonts.poppins(color: SvibeColors.textSecondary, fontSize: 14)),
                          const SizedBox(height: 8),
                          Text('Tap + to add one',
                              style: GoogleFonts.poppins(color: SvibeColors.textSecondary, fontSize: 12)),
                        ],
                      ),
                    );
                  }
                  return ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    itemCount: events.length,
                    itemBuilder: (context, i) => _eventCard(events[i], user.uid),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
              child: Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 59,
                      child: ElevatedButton.icon(
                        onPressed: () => _showAddEvent(user.uid),
                        icon: const Icon(Icons.add, size: 20),
                        label: Text('Add event', style: GoogleFonts.poppins(fontSize: 15, fontWeight: FontWeight.w600)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: SvibeColors.ink,
                          foregroundColor: SvibeColors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(SvibeRadius.button)),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: SizedBox(
                      height: 59,
                      child: OutlinedButton.icon(
                        onPressed: () => context.push('/add-look'),
                        icon: const Icon(Icons.checkroom, size: 20),
                        label: Text('Add a look', style: GoogleFonts.poppins(fontSize: 15, fontWeight: FontWeight.w600)),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: SvibeColors.ink,
                          side: const BorderSide(color: SvibeColors.border),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(SvibeRadius.button)),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _eventCard(Map<String, dynamic> event, String uid) {
    final time = event['time'] as String? ?? '';
    final title = event['title'] as String? ?? '';
    final occasion = event['occasion'] as String? ?? '';
    final eventId = event['id'] as String? ?? '';

    return Dismissible(
      key: Key(eventId),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(color: Colors.red.shade50, borderRadius: BorderRadius.circular(SvibeRadius.card)),
        child: const Icon(Icons.delete, color: Colors.red),
      ),
      onDismissed: (_) {
        ref.read(firestoreServiceProvider).deleteEvent(uid, eventId);
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: SvibeColors.white,
          border: Border.all(color: SvibeColors.border),
          borderRadius: BorderRadius.circular(SvibeRadius.card),
        ),
        child: Row(
          children: [
            Column(
              children: [
                Text(time, style: GoogleFonts.poppins(color: SvibeColors.ink, fontSize: 12, fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                Container(width: 6, height: 6, decoration: const BoxDecoration(color: SvibeColors.pink, shape: BoxShape.circle)),
              ],
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: GoogleFonts.poppins(color: SvibeColors.ink, fontSize: 14, fontWeight: FontWeight.w600)),
                  if (occasion.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(color: SvibeColors.chipGrey, borderRadius: BorderRadius.circular(4)),
                      child: Text(occasion, style: GoogleFonts.poppins(color: SvibeColors.textSecondary, fontSize: 10)),
                    ),
                  ],
                ],
              ),
            ),
            GestureDetector(
              onTap: () => context.push('/checkin'),
              child: Container(
                width: 48, height: 48,
                decoration: BoxDecoration(color: SvibeColors.productBg, borderRadius: BorderRadius.circular(SvibeRadius.image)),
                child: const Icon(Icons.checkroom, color: SvibeColors.textSecondary, size: 24),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showAddEvent(String uid) {
    final titleCtrl = TextEditingController();
    final timeCtrl = TextEditingController();
    String occasion = 'casual';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(SvibeRadius.sheet))),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(24, 24, 24, MediaQuery.of(ctx).viewInsets.bottom + 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Add event', style: GoogleFonts.poppins(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 16),
            TextField(
              controller: titleCtrl,
              decoration: const InputDecoration(hintText: 'Event title', fillColor: SvibeColors.chipGrey),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: timeCtrl,
              decoration: const InputDecoration(hintText: 'Time (e.g. 09:00)', fillColor: SvibeColors.chipGrey),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: ['casual', 'work', 'formal', 'sport', 'date_night'].map((o) =>
                  ChoiceChip(
                    label: Text(o),
                    selected: occasion == o,
                    onSelected: (_) => occasion = o,
                    selectedColor: SvibeColors.pinkLight,
                  ),
              ).toList(),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 59,
              child: ElevatedButton(
                onPressed: () {
                  if (titleCtrl.text.isEmpty) return;
                  ref.read(firestoreServiceProvider).addEvent(uid, {
                    'title': titleCtrl.text,
                    'time': timeCtrl.text,
                    'occasion': occasion,
                    'date': _selectedDate.toIso8601String(),
                  });
                  Navigator.pop(ctx);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: SvibeColors.pink,
                  foregroundColor: SvibeColors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(SvibeRadius.button)),
                ),
                child: Text('Add', style: GoogleFonts.poppins(fontSize: 15, fontWeight: FontWeight.w600)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _monthName(int m) => const ['', 'January', 'February', 'March', 'April', 'May', 'June',
      'July', 'August', 'September', 'October', 'November', 'December'][m];
}
