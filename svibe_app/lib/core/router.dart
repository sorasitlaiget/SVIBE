import 'package:go_router/go_router.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../screens/auth/login_screen.dart';
import '../screens/auth/register_screen.dart';
import '../screens/auth/forgot_password_screen.dart';
import '../screens/auth/reset_password_screen.dart';
import '../screens/onboarding/profile_setup_screen.dart';
import '../screens/onboarding/personal_color_screen.dart';
import '../screens/onboarding/add_first_pieces_screen.dart';
import '../screens/home/home_screen.dart';
import '../screens/wardrobe/wardrobe_screen.dart';
import '../screens/wardrobe/item_detail_screen.dart';
import '../screens/camera/camera_screen.dart';
import '../screens/profile/profile_screen.dart';
import '../screens/plan/plan_screen.dart';
import '../screens/checkin/daily_start_screen.dart';
import '../screens/checkin/checkin_screen.dart';
import '../screens/styling/styling_loading_screen.dart';
import '../screens/swipe/swipe_screen.dart';
import '../screens/outfit/edit_outfit_screen.dart';
import '../widgets/main_shell.dart';
import '../models/clothing_item.dart';

final appRouter = GoRouter(
  initialLocation: '/login',
  redirect: (context, state) {
    final user = FirebaseAuth.instance.currentUser;
    final path = state.uri.toString();
    final authRoutes = ['/login', '/register', '/forgot-password', '/reset-password'];

    if (user == null && !authRoutes.contains(path)) return '/login';
    if (user != null && authRoutes.contains(path)) return '/home';
    return null;
  },
  routes: [
    // Auth
    GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
    GoRoute(path: '/register', builder: (context, state) => const RegisterScreen()),
    GoRoute(path: '/forgot-password', builder: (context, state) => const ForgotPasswordScreen()),
    GoRoute(
      path: '/reset-password',
      builder: (context, state) {
        final code = state.uri.queryParameters['oobCode'] ?? '';
        return ResetPasswordScreen(oobCode: code);
      },
    ),

    // Onboarding
    GoRoute(path: '/profile-setup', builder: (context, state) => const ProfileSetupScreen()),
    GoRoute(path: '/personal-color', builder: (context, state) => const PersonalColorScreen()),
    GoRoute(path: '/add-first-pieces', builder: (context, state) => const AddFirstPiecesScreen()),

    // Main app (tab shell)
    ShellRoute(
      builder: (context, state, child) => MainShell(child: child),
      routes: [
        GoRoute(path: '/home', builder: (context, state) => const HomeScreen()),
        GoRoute(path: '/wardrobe', builder: (context, state) => const WardrobeScreen()),
        GoRoute(path: '/plan', builder: (context, state) => const PlanScreen()),
        GoRoute(path: '/profile', builder: (context, state) => const ProfileScreen()),
      ],
    ),

    // Camera (full screen, no tab bar)
    GoRoute(path: '/camera', builder: (context, state) => const CameraScreen()),

    // Check-in flow
    GoRoute(path: '/daily-start', builder: (context, state) => const DailyStartScreen()),
    GoRoute(path: '/checkin', builder: (context, state) => const CheckinScreen()),
    GoRoute(path: '/add-look', builder: (context, state) => const CheckinScreen(isAddLook: true)),

    // Styling loading
    GoRoute(
      path: '/styling-loading',
      builder: (context, state) {
        final data = state.extra as Map<String, dynamic>?;
        return StylingLoadingScreen(checkinData: data);
      },
    ),

    // Swipe
    GoRoute(
      path: '/swipe',
      builder: (context, state) {
        final outfits = state.extra as List<dynamic>?;
        return SwipeScreen(outfits: outfits);
      },
    ),

    // Item detail
    GoRoute(
      path: '/item-detail',
      builder: (context, state) {
        final item = state.extra as ClothingItem;
        return ItemDetailScreen(item: item);
      },
    ),

    // Edit outfit
    GoRoute(
      path: '/edit-outfit',
      builder: (context, state) {
        final outfit = state.extra as Map<String, dynamic>?;
        return EditOutfitScreen(outfit: outfit);
      },
    ),
  ],
);
