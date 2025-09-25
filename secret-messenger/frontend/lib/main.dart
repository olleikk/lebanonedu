import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'services/auth_service.dart';
import 'services/message_service.dart';
import 'services/contact_service.dart';
import 'services/encryption_service.dart';
import 'screens/splash_screen.dart';
import 'screens/auth/phone_auth_screen.dart';
import 'screens/auth/verification_screen.dart';
import 'screens/home/home_screen.dart';
import 'screens/chat/chat_screen.dart';
import 'screens/contacts/contacts_screen.dart';
import 'utils/theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // Initialize services
  final authService = AuthService();
  final messageService = MessageService();
  final contactService = ContactService();
  final encryptionService = EncryptionService();
  
  // Initialize secure storage
  const storage = FlutterSecureStorage();
  
  runApp(SecretMessengerApp(
    authService: authService,
    messageService: messageService,
    contactService: contactService,
    encryptionService: encryptionService,
  ));
}

class SecretMessengerApp extends StatelessWidget {
  final AuthService authService;
  final MessageService messageService;
  final ContactService contactService;
  final EncryptionService encryptionService;

  const SecretMessengerApp({
    Key? key,
    required this.authService,
    required this.messageService,
    required this.contactService,
    required this.encryptionService,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: authService),
        ChangeNotifierProvider.value(value: messageService),
        ChangeNotifierProvider.value(value: contactService),
        ChangeNotifierProvider.value(value: encryptionService),
      ],
      child: MaterialApp(
        title: 'Secret Messenger',
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: ThemeMode.system,
        debugShowCheckedModeBanner: false,
        home: const AppRouter(),
        routes: {
          '/phone-auth': (context) => const PhoneAuthScreen(),
          '/verification': (context) => const VerificationScreen(),
          '/home': (context) => const HomeScreen(),
          '/chat': (context) => const ChatScreen(),
          '/contacts': (context) => const ContactsScreen(),
        },
      ),
    );
  }
}

class AppRouter extends StatelessWidget {
  const AppRouter({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Consumer<AuthService>(
      builder: (context, authService, child) {
        if (authService.isLoading) {
          return const SplashScreen();
        }
        
        if (authService.isAuthenticated) {
          return const HomeScreen();
        }
        
        return const PhoneAuthScreen();
      },
    );
  }
}