
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

import 'firebase_options.dart';
import 'views/login_screen.dart';
import 'views/attendance_dashboard.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Load environment variables
  
  // Initialize Firebase
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );

    debugPrint('Firebase initialized successfully.');
  } catch (e) {
    debugPrint('Firebase initialization failed: $e');
    rethrow;
  }

  runApp(const AcademicNexusApp());
}

class AcademicNexusApp extends StatelessWidget {
  const AcademicNexusApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Academic Nexus',
      theme: ThemeData(
        primarySwatch: Colors.indigo,
      ),
      home: StreamBuilder<User?>(
        stream: FirebaseAuth.instance.authStateChanges(),
        builder: (context, snapshot) {

          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Scaffold(
              backgroundColor: Color(0xFF212121),
              body: Center(
                child: CircularProgressIndicator(
                  color: Colors.indigoAccent,
                ),
              ),
            );
          }

          if (snapshot.hasError) {
            return const Scaffold(
              body: Center(
                child: Text(
                  'Unable to initialize authentication.',
                  style: TextStyle(color: Colors.white),
                ),
              ),
              backgroundColor: Color(0xFF212121),
            );
          }

          if (snapshot.hasData) {
            return const AttendanceDashboard();
          }

          return const LoginScreen();
        },
      ),
    );
  }
}
