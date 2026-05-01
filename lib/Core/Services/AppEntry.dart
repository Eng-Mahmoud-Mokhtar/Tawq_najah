import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:dio/dio.dart';

import '../../Feature/Auth/presentation/login.dart';
import '../../Feature/Buyer/Home/presentation/view_model/views/HomeStructure.dart';
import '../../Feature/Seller/Home/presentation/view_model/views/HomeStructure.dart';
import '../../Feature/Splash/presentation/view_model/views/SplashScreen.dart';
import '../utiles/Colors.dart';

class AppEntry extends StatefulWidget {
  const AppEntry({super.key});

  @override
  State<AppEntry> createState() => _AppEntryState();
}

class _AppEntryState extends State<AppEntry> {
  bool _isLoading = true;
  bool _isExpired = false;

  String? _token;
  String? _userType;

  @override
  void initState() {
    super.initState();
    _loadAppState();
  }

  Future<void> _loadAppState() async {
    final storage = const FlutterSecureStorage();

    try {
      _token = await storage.read(key: 'user_token');
      _userType = await storage.read(key: 'user_type');
      if (_token == null || _userType == null) {
        _finish();
        return;
      }
      if (_userType != 'customer' && _userType != 'saller') {
        _finish();
        return;
      }
      bool isValid = await _checkToken(_token!);
      if (!isValid) {
        _isExpired = true;
        await storage.delete(key: 'user_token');
        await storage.delete(key: 'user_type');
      }

    } catch (e) {
      _finish();
      return;
    }

    _finish();
  }

  void _finish() {
    if (!mounted) return;
    setState(() {
      _isLoading = false;
    });
  }

  Future<bool> _checkToken(String token) async {
    try {
      final response = await Dio().get(
        'https://api.example.com/check-token',
        options: Options(
          headers: {
            'Authorization': 'Bearer $token',
          },
        ),
      );
      return response.statusCode == 200;
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) {
        return false;
      }
      rethrow;
    }
  }

  @override
  Widget build(BuildContext context) {

    if (_isLoading) {
      return const Scaffold(
        backgroundColor: SecoundColor,
        body: Center(child: CircularProgressIndicator()),
      );
    }
    if (_isExpired) {
      return const LoginScreen();
    }
    if (_token != null && _userType != null) {
      if (_userType == 'customer') {
        return const HomeStructure();
      } else if (_userType == 'saller') {
        return const HomeStructureSeller();
      }
    }
    return const SplashScreen();
  }
}
