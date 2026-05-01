import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:dio/dio.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../../../Core/Services/api_constants.dart';
import '../../../../../generated/l10n.dart';
import 'SellerCompleteRegisterState.dart';

class SellerCompleteRegisterCubit extends Cubit<SellerCompleteRegisterState> {
  final Dio dio;
  Map<String, dynamic>? lastResponseData;

  SellerCompleteRegisterCubit({required this.dio})
      : super(const SellerCompleteRegisterState()) {
    dio.options = BaseOptions(
      baseUrl: ApiConstants.baseUrl,
      connectTimeout: const Duration(seconds: 60),
      receiveTimeout: const Duration(seconds: 120),
      sendTimeout: const Duration(seconds: 120),
      headers: {
        'Accept': 'application/json',
      },
      validateStatus: (status) => true,
      followRedirects: true,
    );
    dio.interceptors.add(LogInterceptor(
      requestHeader: true,
      requestBody: true,
      responseHeader: true,
      responseBody: true,
    ));
  }

  String _safeFilename(String pathOrName) {
    final p = pathOrName;
    final lastSlash = p.lastIndexOf('/');
    final lastBack = p.lastIndexOf('\\');
    final cut = [lastSlash, lastBack].reduce((a, b) => a > b ? a : b);
    if (cut != -1 && cut + 1 < p.length) return p.substring(cut + 1);
    return p;
  }

  Future<void> completeRegisterMultipart(
      Map<String, dynamic> formData,
      BuildContext context, {
        String? imageFilePath,
        Uint8List? imageBytes,
        String? imageName,
        String? commercialRegisterFilePath,
        Uint8List? commercialRegisterBytes,
        String? commercialRegisterName,
      }) async {
    final s = S.of(context);
    emit(state.copyWith(isLoading: true, errors: {}, serverError: null));

    try {
      final validationErrors = _validateCompleteForm(formData, s);
      if (validationErrors.isNotEmpty) {
        emit(state.copyWith(isLoading: false, errors: validationErrors));
        return;
      }

      final String activityRaw = (formData['activity_type'] ?? '').toString().trim();
      final String countBranchesStr = (formData['count_branches'] ?? '').toString();
      final String areaStr = (formData['area'] ?? '').toString();
      final String periodStr = (formData['period'] ?? '').toString();

      final form = FormData();
      form.fields.add(MapEntry('type', 'saller'));
      form.fields.add(MapEntry('username', (formData['username'] ?? formData['name'] ?? '').toString().trim()));
      form.fields.add(MapEntry('email', (formData['email'] ?? '').toString()));
      form.fields.add(MapEntry('code_phone', (formData['code_phone'] ?? '').toString()));
      form.fields.add(MapEntry('phone', (formData['phone'] ?? '').toString()));
      form.fields.add(MapEntry('country', (formData['country'] ?? '').toString()));
      form.fields.add(MapEntry('password', (formData['password'] ?? '').toString()));
      form.fields.add(MapEntry('password_confirmation', (formData['password'] ?? '').toString()));
      form.fields.add(MapEntry('location', (formData['location'] ?? '').toString()));
      form.fields.add(MapEntry('city', (formData['city'] ?? '').toString()));
      form.fields.add(MapEntry('activity_type', activityRaw));
      form.fields.add(MapEntry('count_branches', countBranchesStr));
      form.fields.add(MapEntry('area', areaStr));
      form.fields.add(MapEntry('period', periodStr));

      final String referralBy = (formData['referral_by'] ?? formData['referral_code'] ?? '').toString().trim();
      if (referralBy.isNotEmpty) {
        form.fields.add(MapEntry('referral_by', referralBy));
      }

      String linkFacebook = (formData['linkFacebook'] ?? '').toString();
      String linkWhatsapp = (formData['linkWhatsapp'] ?? '').toString();
      String linkInsta = (formData['linkInsta'] ?? '').toString();
      String linkSnab = (formData['linkSnab'] ?? '').toString();

      final socialLinks = formData['social_links'] as List<Map<String, dynamic>>? ?? [];
      for (final link in socialLinks) {
        final type = (link['type'] ?? '').toString().toLowerCase();
        final url = (link['url'] ?? '').toString();
        if (type == 'facebook' && url.isNotEmpty) linkFacebook = url;
        if (type == 'whatsapp' && url.isNotEmpty) linkWhatsapp = url;
        if (type == 'instagram' && url.isNotEmpty) linkInsta = url;
        if (type == 'snapchat' && url.isNotEmpty) linkSnab = url;
      }
      form.fields.add(MapEntry('linkFacebook', linkFacebook));
      form.fields.add(MapEntry('linkWhatsapp', linkWhatsapp));
      form.fields.add(MapEntry('linkInsta', linkInsta));
      form.fields.add(MapEntry('linkSnab', linkSnab));

      if (imageBytes != null && (imageName?.isNotEmpty ?? false)) {
        form.files.add(MapEntry('image', MultipartFile.fromBytes(imageBytes, filename: imageName)));
      } else if (imageFilePath != null && imageFilePath.isNotEmpty && !kIsWeb) {
        form.files.add(MapEntry('image', await MultipartFile.fromFile(imageFilePath, filename: _safeFilename(imageFilePath))));
      }

      if (commercialRegisterBytes != null && (commercialRegisterName?.isNotEmpty ?? false)) {
        form.files.add(MapEntry('commercial_register', MultipartFile.fromBytes(commercialRegisterBytes, filename: commercialRegisterName)));
      } else if (commercialRegisterFilePath != null && commercialRegisterFilePath.isNotEmpty && !kIsWeb) {
        form.files.add(MapEntry('commercial_register', await MultipartFile.fromFile(commercialRegisterFilePath, filename: _safeFilename(commercialRegisterFilePath))));
      }

      if (formData['branches'] != null && formData['branches'] is List) {
        final branches = (formData['branches'] as List);
        final addresses = <String>[];
        for (final b in branches) {
          if (b is Map) {
            final loc = (b['location'] ?? '').toString().trim();
            if (loc.isNotEmpty) addresses.add(loc);
          } else if (b is String) {
            final loc = b.trim();
            if (loc.isNotEmpty) addresses.add(loc);
          }
        }
        for (int i = 0; i < addresses.length; i++) {
          form.fields.add(MapEntry('branches[$i]', addresses[i]));
        }
      }

      final response = await dio.post(
        '/user/auth/register',
        data: form,
        options: Options(
          contentType: 'multipart/form-data',
          receiveTimeout: const Duration(seconds: 30),
          sendTimeout: const Duration(seconds: 30),
        ),
      );

      _handleResponse(response, context);
    } on DioException catch (e) {
      _handleDioError(e, context);
    } catch (e) {
      emit(state.copyWith(
        isLoading: false,
        serverError: s.registrationFailed,
        showGlobalError: true,
        shouldShowFinalDialog: true,
      ));
    }
  }

  void _handleResponse(Response response, BuildContext context) {
    final data = response.data;
    if (response.statusCode == 200 || response.statusCode == 201 || response.statusCode == 308) {
      if (data is Map && data['errors'] != null) {
        _handleApiError(data, context);
        return;
      }
      lastResponseData = data;
      print('=== Registration Success Response ===');
      print(data);
      emit(state.copyWith(
        isLoading: false,
        isSuccess: true,
        errors: {},
        showGlobalError: false,
        shouldShowFinalDialog: false,
      ));
    } else {
      _handleApiError(response.data, context);
    }
  }

  String _getUserFriendlyErrorMessage(String error, S s) {
    final errorLower = error.toLowerCase();
    if (errorLower.contains('username') && errorLower.contains('required')) return s.usernameRequired;
    else if (errorLower.contains('email') && errorLower.contains('already')) return s.emailUsed;
    else if (errorLower.contains('phone') && errorLower.contains('already')) return s.phoneUsed;
    else if (errorLower.contains('password') && errorLower.contains('weak')) return s.passwordWeak;
    else if (errorLower.contains('network') || errorLower.contains('connection')) return s.networkError;
    else if (errorLower.contains('server') || errorLower.contains('unavailable')) return s.serverUnavailable;
    else if (errorLower.contains('validation') || errorLower.contains('required')) return s.validationError;
    else if (errorLower.contains('timeout')) return s.timeoutError;
    else if (errorLower.contains('email') && errorLower.contains('required')) return s.emailRequired;
    else if (errorLower.contains('phone') && errorLower.contains('required')) return s.phoneRequired;
    else if (errorLower.contains('password') && errorLower.contains('required')) return s.passwordRequired;
    else if (errorLower.contains('country') && errorLower.contains('required')) return s.countryRequired;
    else if (errorLower.contains('city') && errorLower.contains('required')) return s.cityRequired;
    else if (errorLower.contains('location') && errorLower.contains('required')) return s.locationRequired;
    return s.registrationFailed;
  }

  void _handleApiError(dynamic errorData, BuildContext context) {
    final s = S.of(context);
    final errors = <String, String>{};
    if (errorData is Map && errorData['errors'] != null) {
      final errorMap = errorData['errors'] as Map;
      errorMap.forEach((key, value) {
        final keyString = key.toString();
        if (value is List && value.isNotEmpty) {
          final errorMessage = value.first.toString();
          errors[keyString] = _getUserFriendlyErrorMessage(errorMessage, s);
        } else if (value is String) {
          errors[keyString] = _getUserFriendlyErrorMessage(value, s);
        }
      });
      emit(state.copyWith(
        isLoading: false,
        errors: errors,
        serverError: null,
        showGlobalError: false,
        shouldShowFinalDialog: true,
      ));
    } else {
      final errorMessage = errorData is Map && errorData['message'] != null
          ? _getUserFriendlyErrorMessage(errorData['message'].toString(), s)
          : s.registrationFailed;
      emit(state.copyWith(
        isLoading: false,
        serverError: errorMessage,
        showGlobalError: true,
        shouldShowFinalDialog: true,
      ));
    }
  }

  void _handleDioError(DioException e, BuildContext context) {
    final s = S.of(context);
    String errorMessage;
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.connectionError:
      case DioExceptionType.unknown:
        errorMessage = s.networkError;
        break;
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        errorMessage = s.timeoutError;
        break;
      default:
        errorMessage = s.defaultError;
    }
    emit(state.copyWith(
      isLoading: false,
      serverError: errorMessage,
      showGlobalError: true,
      shouldShowFinalDialog: true,
    ));
  }

  Map<String, String> _validateCompleteForm(Map<String, dynamic> formData, S s) {
    final errors = <String, String>{};

    if (formData['name']?.toString().trim().isEmpty ?? true) {
      errors['name'] = s.nameRequired;
    } else if ((formData['name'] as String).length < 3) {
      errors['name'] = s.nameMinLength;
    }

    if (formData['email']?.toString().trim().isEmpty ?? true) {
      errors['email'] = s.emailRequired;
    } else if (!_isValidEmail(formData['email'].toString())) {
      errors['email'] = s.emailInvalid;
    }

    if (formData['password']?.toString().isEmpty ?? true) {
      errors['password'] = s.passwordRequired;
    } else if ((formData['password'] as String).length < 6) {
      errors['password'] = s.passwordLength;
    }

    if (formData['code_phone']?.toString().isEmpty ?? true) {
      errors['code_phone'] = s.countryCodeRequired;
    }

    if (formData['phone']?.toString().trim().isEmpty ?? true) {
      errors['phone'] = s.phoneRequired;
    } else if (!_isValidPhoneNumber(formData['phone'].toString())) {
      errors['phone'] = s.invalidPhone;
    }

    if (formData['country']?.toString().trim().isEmpty ?? true) {
      errors['country'] = s.countryRequired;
    }

    if (formData['city']?.toString().trim().isEmpty ?? true) {
      errors['city'] = s.cityRequired;
    }

    if (formData['location']?.toString().trim().isEmpty ?? true) {
      errors['location'] = s.locationRequired;
    }

    if (formData['activity_type']?.toString().trim().isEmpty ?? true) {
      errors['activity_type'] = s.pleaseSelectCategory;
    }

    if (formData['count_branches']?.toString().trim().isEmpty ?? true) {
      errors['count_branches'] = s.fieldRequired;
    } else {
      final count = int.tryParse(formData['count_branches'].toString());
      if (count == null || count <= 0) errors['count_branches'] = s.fieldRequired;
    }

    if (formData['area']?.toString().trim().isEmpty ?? true) {
      errors['area'] = s.fieldRequired;
    } else {
      final area = double.tryParse(formData['area'].toString());
      if (area == null || area <= 0) errors['area'] = s.fieldRequired;
    }

    if (formData['period']?.toString().trim().isEmpty ?? true) {
      errors['period'] = s.fieldRequired;
    } else {
      final period = int.tryParse(formData['period'].toString().trim());
      if (period == null || period <= 0) errors['period'] = s.fieldRequired;
    }

    final branches = formData['branches'] as List<dynamic>? ?? [];
    for (int i = 0; i < branches.length; i++) {
      final branch = branches[i];
      if (branch is Map) {
        final location = branch['location']?.toString() ?? '';
        if (location.trim().isEmpty) errors['branch_location_$i'] = s.fieldRequired;
      } else if (branch is String) {
        if (branch.trim().isEmpty) errors['branch_location_$i'] = s.fieldRequired;
      }
    }
    return errors;
  }

  bool _isValidEmail(String email) => RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$').hasMatch(email);
  bool _isValidPhoneNumber(String phone) => RegExp(r'^[0-9]{7,15}$').hasMatch(phone);

  void registerSeller(
      Map<String, dynamic> formData,
      BuildContext context, {
        String? imageFilePath,
        Uint8List? imageBytes,
        String? imageName,
        String? commercialRegisterFilePath,
        Uint8List? commercialRegisterBytes,
        String? commercialRegisterName,
      }) {
    completeRegisterMultipart(
      formData,
      context,
      imageFilePath: imageFilePath,
      imageBytes: imageBytes,
      imageName: imageName,
      commercialRegisterFilePath: commercialRegisterFilePath,
      commercialRegisterBytes: commercialRegisterBytes,
      commercialRegisterName: commercialRegisterName,
    );
  }

  void removeFieldError(String fieldName) {
    final newErrors = Map<String, String>.from(state.errors);
    newErrors.remove(fieldName);
    emit(state.copyWith(errors: newErrors));
  }

  void resetFinalDialog() {
    emit(state.copyWith(shouldShowFinalDialog: false));
  }
}
