import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:image/image.dart' as img;
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import '../../../../../../Core/Services/api_constants.dart';
import '../../../../../../Core/Widgets/AppBar.dart';
import '../../../../../../Core/utiles/Colors.dart';
import '../../../../../../generated/l10n.dart';
import '../MyPosts_Cubit.dart';

class ApiServiceForAd {
  static final Dio dio = Dio(
    BaseOptions(
      baseUrl: ApiConstants.baseUrl,
      headers: {"Accept": "application/json"},
      connectTimeout: const Duration(seconds: 20),
      receiveTimeout: const Duration(seconds: 20),
    ),
  );

  static bool _isInterceptorAdded = false;

  static void addAuthInterceptor() {
    if (_isInterceptorAdded) return;

    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          const storage = FlutterSecureStorage();
          final token = await storage.read(key: 'user_token');
          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          return handler.next(options);
        },
        onError: (DioException e, handler) {
          return handler.next(e);
        },
      ),
    );
    _isInterceptorAdded = true;
  }
}

class CreatePost extends StatefulWidget {
  final Map<String, dynamic>? adToEdit;
  final int? adId;
  final bool isEditing;

  const CreatePost({
    super.key,
    this.adToEdit,
    this.adId,
    this.isEditing = false,
  });

  @override
  State<CreatePost> createState() => _CreatePostState();
}

class _CreatePostState extends State<CreatePost> {
  final TextEditingController nameController = TextEditingController();
  final TextEditingController priceController = TextEditingController();
  final TextEditingController discountController = TextEditingController();
  final TextEditingController descriptionController = TextEditingController();
  final TextEditingController socialLinkController = TextEditingController();
  List<dynamic> selectedImages = [];
  final List<Map<String, dynamic>> socialLinks = [];
  final ImagePicker _picker = ImagePicker();
  final FlutterSecureStorage _secureStorage = const FlutterSecureStorage();
  late Dio _dio;
  bool _isSubmitting = false;
  bool _isProcessingPayment = false;
  bool _showWebView = false;
  String? _checkoutUrlDynamic;
  bool _isPaymentCompleted = false;
  bool _isDialogShowing = false;
  String? _token;
  String? _nameError;
  String? _priceError;
  String? _discountError;
  String? _descriptionError;
  String? _imagesError;
  bool _socialLinkError = false;
  String? _linkInsta;
  String? _linkWhatsapp;
  String? _linkSnab;
  String? _linkFacebook;
  InAppWebViewController? _webViewController;
  String? _currentAdId;
  List<int> _originalImageIds = [];

  int? _extractImageIdFromUrl(String url) {
    try {
      final regex = RegExp(r'/media/(\d+)/');
      final match = regex.firstMatch(url);
      if (match != null && match.groupCount >= 1) {
        return int.tryParse(match.group(1)!);
      }
      return null;
    } catch (e) {
      return null;
    }
  }

  @override
  void initState() {
    super.initState();

    _dio = Dio(
      BaseOptions(
        baseUrl: ApiConstants.baseUrl,
        connectTimeout: const Duration(seconds: 60),
        receiveTimeout: const Duration(seconds: 120),
        sendTimeout: const Duration(seconds: 60),
      ),
    );

    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          _token ??= await _getToken();
          if (_token != null && _token!.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $_token';
          }
          return handler.next(options);
        },
        onResponse: (response, handler) {
          return handler.next(response);
        },
        onError: (DioException error, handler) {
          return handler.next(error);
        },
      ),
    );

    _loadToken();

    if (widget.adToEdit != null && widget.isEditing) {
      _loadAdForEdit();
    }
  }

  @override
  void dispose() {
    _isPaymentCompleted = false;
    _isDialogShowing = false;
    super.dispose();
  }

  Future<String?> _getToken() async {
    try {
      final secureToken = await _secureStorage.read(key: 'user_token');
      if (secureToken != null && secureToken.isNotEmpty) {
        if (secureToken.startsWith('Bearer ')) {
          return secureToken.substring(7);
        }
        return secureToken;
      }

      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('token') ??
          prefs.getString('auth_token') ??
          prefs.getString('access_token');
      return token;
    } catch (_) {
      return null;
    }
  }

  Future<void> _loadToken() async {
    _token = await _getToken();
  }

  void _loadAdForEdit() {
    final ad = widget.adToEdit!;

    nameController.text = ad['name'] ?? '';

    final priceValue = ad['price'] ?? ad['price_after_discount'] ?? '0';
    priceController.text = priceValue.toString();

    discountController.text = ad['discount']?.toString() ?? '0';
    descriptionController.text = ad['description'] ?? '';

    _loadSocialLinksFromAd(ad);

    selectedImages.clear();
    _originalImageIds.clear();

    List<dynamic> imagesSource = ad['images'] ?? ad['image'] ?? [];

    for (var item in imagesSource) {
      String? imageUrl;
      int? imageId;

      if (item is Map<String, dynamic>) {
        imageUrl = item['url']?.toString();
        imageId = item['id'] != null ? int.tryParse(item['id'].toString()) : null;
      } else if (item is String) {
        imageUrl = item;
        imageId = _extractImageIdFromUrl(imageUrl);
      }

      if (imageUrl != null && imageUrl.isNotEmpty) {
        selectedImages.add({
          'id': imageId,
          'url': imageUrl,
          'isNew': false,
          'isEdited': false,
          'data': null,
        });

        if (imageId != null) {
          _originalImageIds.add(imageId);
        }
      }
    }

    setState(() {});
  }

  void _loadSocialLinksFromAd(Map<String, dynamic> ad) {
    socialLinks.clear();

    final List<Map<String, String>> linkMappings = [
      {'key': 'linkInsta', 'platform': 'instagram'},
      {'key': 'linkWhatsapp', 'platform': 'whatsapp'},
      {'key': 'linkSnab', 'platform': 'snapchat'},
      {'key': 'linkFacebook', 'platform': 'facebook'},
    ];

    for (var mapping in linkMappings) {
      final key = mapping['key']!;
      String? linkValue;

      if (ad[key] != null &&
          ad[key].toString().trim().isNotEmpty &&
          ad[key].toString() != 'null') {
        linkValue = ad[key].toString();
      } else if (ad['social_links'] != null && ad['social_links'] is List) {
        for (var socialLink in ad['social_links']) {
          if (socialLink is Map) {
            final url = socialLink['url']?.toString();
            if (url != null && url.isNotEmpty) {
              final detected = detectPlatform(url);
              if (detected != null &&
                  detected['name']?.toString().toLowerCase() ==
                      mapping['platform']) {
                linkValue = url;
                break;
              }
            }
          } else if (socialLink is String && socialLink.isNotEmpty) {
            final detected = detectPlatform(socialLink);
            if (detected != null &&
                detected['name']?.toString().toLowerCase() ==
                    mapping['platform']) {
              linkValue = socialLink;
              break;
            }
          }
        }
      }

      if (linkValue != null &&
          linkValue.trim().isNotEmpty &&
          linkValue != 'null') {
        final normalized = normalizeLink(linkValue);
        final platform = detectPlatform(normalized);
        if (platform != null) {
          socialLinks.add({
            'url': normalized,
            'icon': platform['icon'] ?? Icons.link,
            'color': platform['color'] ?? Colors.grey,
          });
        }
      }
    }

    _syncIndividualLinksFromSocialLinks();
  }

  void _syncIndividualLinksFromSocialLinks() {
    _linkInsta = null;
    _linkWhatsapp = null;
    _linkSnab = null;
    _linkFacebook = null;

    for (var link in socialLinks) {
      final url = link['url']?.toString() ?? '';
      if (url.isNotEmpty) {
        final platform = detectPlatform(url);
        if (platform != null) {
          final platformName = platform['name']?.toString().toLowerCase() ?? '';
          if (platformName.contains('instagram')) {
            _linkInsta = url;
          } else if (platformName.contains('whatsapp')) {
            _linkWhatsapp = url;
          } else if (platformName.contains('snapchat')) {
            _linkSnab = url;
          } else if (platformName.contains('facebook')) {
            _linkFacebook = url;
          }
        }
      }
    }
  }

  void _updateLinkFieldsFromSocialLinks() {
    _linkInsta = null;
    _linkWhatsapp = null;
    _linkSnab = null;
    _linkFacebook = null;

    for (var link in socialLinks) {
      final url = link['url']?.toString() ?? '';
      if (url.isNotEmpty) {
        final platform = detectPlatform(url);
        if (platform != null) {
          final platformName = platform['name']?.toString().toLowerCase() ?? '';
          if (platformName.contains('instagram')) {
            _linkInsta = url;
          } else if (platformName.contains('whatsapp')) {
            _linkWhatsapp = url;
          } else if (platformName.contains('snapchat')) {
            _linkSnab = url;
          } else if (platformName.contains('facebook')) {
            _linkFacebook = url;
          }
        }
      }
    }
  }
  void _saveSocialLinksFromUI() {
    // هذه الدالة خاصة بحالة التعديل فقط
    _linkInsta = null;
    _linkWhatsapp = null;
    _linkSnab = null;
    _linkFacebook = null;

    for (var link in socialLinks) {
      final url = link['url']?.toString() ?? '';
      if (url.isNotEmpty) {
        final platform = detectPlatform(url);
        if (platform != null) {
          final platformName = platform['name']?.toString().toLowerCase() ?? '';
          if (platformName.contains('instagram')) {
            _linkInsta = url;
          } else if (platformName.contains('whatsapp')) {
            _linkWhatsapp = url;
          } else if (platformName.contains('snapchat')) {
            _linkSnab = url;
          } else if (platformName.contains('facebook')) {
            _linkFacebook = url;
          }
        }
      }
    }

    // للتصحيح - يمكنك إزالة هذه الـ print بعد التأكد من العمل
    print('=== Saved Social Links for Update ===');
    print('Instagram: $_linkInsta');
    print('WhatsApp: $_linkWhatsapp');
    print('Snapchat: $_linkSnab');
    print('Facebook: $_linkFacebook');
  }
  void _removeSocialLink(int index) {
    final removedLink = socialLinks[index];
    final url = removedLink['url']?.toString() ?? '';
    final platform = detectPlatform(url);
    if (platform != null) {
      final platformName = platform['name']?.toString().toLowerCase() ?? '';
      if (platformName.contains('instagram')) {
        _linkInsta = null;
      } else if (platformName.contains('whatsapp')) {
        _linkWhatsapp = null;
      } else if (platformName.contains('snapchat')) {
        _linkSnab = null;
      } else if (platformName.contains('facebook')) {
        _linkFacebook = null;
      }
    }
    socialLinks.removeAt(index);
    setState(() {});
  }

  Future<Uint8List> _compressImageForWeb(Uint8List bytes) async {
    final originalImage = img.decodeImage(bytes);
    if (originalImage == null) return bytes;
    final compressedImage = img.copyResize(originalImage, width: 1200);
    final compressedBytes = img.encodeJpg(compressedImage, quality: 80);
    return Uint8List.fromList(compressedBytes);
  }

  Future<MultipartFile> _createMultipartFile(
      dynamic image,
      String fieldName,
      ) async {
    if (image is Uint8List) {
      Uint8List bytes = image;
      if (bytes.length > 1024 * 1024) {
        bytes = await _compressImageForWeb(bytes);
      }
      return MultipartFile.fromBytes(
        bytes,
        filename: 'image_${DateTime.now().millisecondsSinceEpoch}.jpg',
      );
    } else if (image is File) {
      return await MultipartFile.fromFile(
        image.path,
        filename: image.path.split('/').last,
      );
    } else {
      throw Exception('Unsupported image type');
    }
  }

  Future<bool> _deleteImage(int imageId) async {
    try {
      final response = await _dio.delete(
        '/user/delete-image-ads/$imageId',
        options: Options(headers: {'Accept': 'application/json'}),
      );
      return response.statusCode == 200 || response.statusCode == 201;
    } catch (e) {
      return false;
    }
  }

  Future<bool> _addNewImage(int adId, dynamic newImage) async {
    try {
      final formData = FormData();
      final multipartFile = await _createMultipartFile(newImage, 'image');
      formData.files.add(MapEntry('image', multipartFile));

      final response = await _dio.post(
        '/user/add-image-ads/$adId',
        data: formData,
        options: Options(headers: {'Accept': 'application/json'}),
      );
      return response.statusCode == 200 || response.statusCode == 201;
    } catch (e) {
      return false;
    }
  }

  void _removeImage(int index) {
    final imageItem = selectedImages[index];

    if (imageItem is Map && imageItem['id'] != null && imageItem['isNew'] != true) {
      final int imageId = imageItem['id'] as int;

      _deleteImage(imageId).then((success) {
        if (success) {
          setState(() {
            selectedImages.removeAt(index);
          });
          _validateImages();
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Failed to delete image')),
          );
        }
      });
    } else {
      setState(() {
        selectedImages.removeAt(index);
      });
      _validateImages();
    }
  }

  Future<void> _pickImages() async {
    if (selectedImages.length >= 10) {
      _showResultDialog(
        title: S.of(context).imageLimit,
        content: S.of(context).max10Images,
        icon: Icons.warning_amber_rounded,
        iconColor: Colors.orange,
        confirmText: S.of(context).ok,
      );
      return;
    }

    final List<XFile>? picked = await _picker.pickMultiImage(
      imageQuality: 80,
      maxWidth: 1200,
    );

    if (picked != null && picked.isNotEmpty) {
      final List<dynamic> newImages = [];
      for (var xfile in picked) {
        if (kIsWeb) {
          final bytes = await xfile.readAsBytes();
          newImages.add({'data': bytes, 'isNew': true, 'isEdited': false});
        } else {
          newImages.add({
            'data': File(xfile.path),
            'isNew': true,
            'isEdited': false,
          });
        }
      }

      setState(() {
        _imagesError = null;
        selectedImages.addAll(newImages);
      });
    }
  }

  void _validateImages() {
    if (selectedImages.isEmpty) {
      setState(() => _imagesError = S.of(context).imageRequired);
    } else {
      setState(() => _imagesError = null);
    }
  }

  Future<void> _updateAd() async {
    final s = S.of(context);

    if (widget.adId == null) {
      _showResultDialog(
        title: s.error,
        content: 'Ad ID is missing',
        icon: Icons.error_outline,
        iconColor: const Color(0xffDD0C0C),
        confirmText: s.ok,
      );
      return;
    }

    if (!_validateForm()) return;

    try {
      final double originalPrice =
          double.tryParse(priceController.text) ?? 0.0;

      final double discountValue =
      discountController.text.trim().isNotEmpty
          ? double.tryParse(discountController.text) ?? 0.0
          : 0.0;

      if (discountValue > 100) {
        _showResultDialog(
          title: s.error,
          content: 'الخصم لا يمكن أن يتجاوز 100%',
          icon: Icons.error_outline,
          iconColor: const Color(0xffDD0C0C),
          confirmText: s.ok,
        );
        return;
      }

      final double priceAfterDiscount =
          originalPrice - (originalPrice * discountValue / 100);

      final formData = FormData();

      /// =========================
      /// ✅ البيانات الأساسية
      /// =========================
      formData.fields.addAll([
        MapEntry('name', nameController.text.trim()),
        MapEntry('description', descriptionController.text.trim()),
        MapEntry('price', originalPrice.toString()),
        MapEntry('price_after_discount', priceAfterDiscount.toString()),
        MapEntry('discount', discountValue.toString()),
      ]);

      /// =========================
      /// 🔥 معالجة اللينكات (الحل الحقيقي)
      /// =========================

      String? insta;
      String? whatsapp;
      String? snap;
      String? facebook;

      for (var link in socialLinks) {
        final url = link['url']?.toString() ?? '';
        if (url.isEmpty) continue;

        final platform = detectPlatform(url);
        if (platform == null) continue;

        final name = platform['name']?.toString().toLowerCase() ?? '';

        if (name.contains('instagram')) {
          insta = url;
        } else if (name.contains('whatsapp')) {
          whatsapp = url;
        } else if (name.contains('snapchat')) {
          snap = url;
        } else if (name.contains('facebook')) {
          facebook = url;
        }
      }

      /// ✅ هنا السحر 👇
      formData.fields.addAll([
        MapEntry('linkInsta', insta ?? 'null'),
        MapEntry('linkWhatsapp', whatsapp ?? 'null'),
        MapEntry('linkSnab', snap ?? 'null'),
        MapEntry('linkFacebook', facebook ?? 'null'),
      ]);

      print('=== FINAL LINKS SENT ===');
      print('Insta: $insta');
      print('WhatsApp: $whatsapp');
      print('Snap: $snap');
      print('Facebook: $facebook');

      /// =========================
      /// 🖼️ الصور
      /// =========================
      for (int i = 0; i < selectedImages.length; i++) {
        final image = selectedImages[i];

        if (image is Map && image['url'] != null && image['isNew'] != true) {
          /// صورة قديمة → نسيبها
          continue;
        }

        try {
          final imageData =
          image is Map ? image['data'] : image;

          final multipartFile =
          await _createMultipartFile(imageData, 'images[$i]');

          formData.files.add(MapEntry('images[$i]', multipartFile));
        } catch (_) {}
      }

      /// =========================
      /// 🚀 API CALL
      /// =========================
      final response = await _dio.post(
        '/user/products/update-ad/${widget.adId}',
        data: formData,
        options: Options(
          headers: {'Accept': 'application/json'},
          receiveTimeout: const Duration(seconds: 90),
        ),
      );

      print('=== API Response ===');
      print(response.data);

      if (response.statusCode == 200 || response.statusCode == 201) {
        final responseData = response.data;

        if (responseData is Map &&
            (responseData['status'] == 200 ||
                responseData['success'] == true)) {
          final updatedAd = {
            'id': widget.adId,
            'name': nameController.text.trim(),
            'description': descriptionController.text.trim(),
            'price': originalPrice,
            'price_after_discount': priceAfterDiscount,
            'discount': discountValue,
            'linkInsta': insta,
            'linkWhatsapp': whatsapp,
            'linkSnab': snap,
            'linkFacebook': facebook,
          };

          try {
            if (mounted) {
              final cubit = context.read<MyPostsCubit>();
              cubit.updateAd(widget.adId!, updatedAd);
            }
          } catch (_) {}

          _showResultDialog(
            title: s.editedSuccessfully,
            content: s.adUpdated,
            icon: Icons.gpp_good_outlined,
            iconColor: Colors.green,
            confirmText: s.ok,
            onConfirm: () => Navigator.pop(context, true),
          );
        } else {
          _showResultDialog(
            title: s.error,
            content: responseData?['message'] ?? s.somethingWentWrong,
            icon: Icons.error_outline,
            iconColor: const Color(0xffDD0C0C),
            confirmText: s.ok,
          );
        }
      } else {
        _showResultDialog(
          title: s.error,
          content: s.connectionTimeout,
          icon: Icons.error_outline,
          iconColor: const Color(0xffDD0C0C),
          confirmText: s.ok,
        );
      }
    } catch (e) {
      print('=== Exception ===');
      print(e);

      _showResultDialog(
        title: s.error,
        content: s.connectionTimeout,
        icon: Icons.error_outline,
        iconColor: const Color(0xffDD0C0C),
        confirmText: s.ok,
      );
    }
  }

  String normalizeLink(String url) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    return 'https://$trimmed';
  }

  Map<String, dynamic>? detectPlatform(String url) {
    final urlStr = url.toLowerCase();
    if (urlStr.contains('facebook') ||
        urlStr.contains('fb.me') ||
        urlStr.contains('fb.com')) {
      return {
        'name': 'Facebook',
        'icon': FontAwesomeIcons.facebook,
        'color': Colors.blue,
      };
    } else if (urlStr.contains('instagram') || urlStr.contains('instagr.am')) {
      return {
        'name': 'Instagram',
        'icon': FontAwesomeIcons.instagram,
        'color': Colors.purple,
      };
    } else if (urlStr.contains('whatsapp') || urlStr.contains('wa.me')) {
      return {
        'name': 'WhatsApp',
        'icon': FontAwesomeIcons.whatsapp,
        'color': Colors.green,
      };
    } else if (urlStr.contains('snapchat') || urlStr.contains('snap')) {
      return {
        'name': 'Snapchat',
        'icon': FontAwesomeIcons.snapchat,
        'color': Colors.amber[700],
      };
    }
    return null;
  }

  void _showResultDialog({
    required String title,
    required String content,
    required IconData icon,
    required Color iconColor,
    required String confirmText,
    VoidCallback? onConfirm,
  }) {
    final w = MediaQuery.of(context).size.width;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xfffafafa),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(w * 0.03),
        ),
        title: Column(
          children: [
            Icon(icon, color: iconColor, size: w * 0.12),
            SizedBox(height: w * 0.02),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: w * 0.035,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        content: Text(
          content,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: w * 0.03, color: Colors.grey[700]),
        ),
        actions: [
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: KprimaryColor),
              onPressed: () {
                Navigator.pop(ctx);
                onConfirm?.call();
              },
              child: Text(
                confirmText,
                style: TextStyle(color: Colors.white, fontSize: w * 0.035),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showCustomDialog({
    required String message,
    required bool isSuccess,
    bool isPending = false,
  }) async {
    if (_isDialogShowing || !mounted) return;
    _isDialogShowing = true;
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          title: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(30),
                decoration: BoxDecoration(
                  color: isSuccess
                      ? Colors.green.withOpacity(0.1)
                      : isPending
                      ? Colors.orange.withOpacity(0.1)
                      : KprimaryColor.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: Text(
                  isSuccess
                      ? '✓'
                      : isPending
                      ? '⏳'
                      : '!',
                  style: TextStyle(
                    fontSize: 40,
                    color: isSuccess
                        ? Colors.green
                        : isPending
                        ? Colors.orange
                        : KprimaryColor,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                isSuccess
                    ? S.of(context).successTitle
                    : isPending
                    ? S.of(context).pending
                    : S.of(context).securePayment,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: isSuccess
                      ? Colors.green
                      : isPending
                      ? Colors.orange
                      : KprimaryColor,
                ),
              ),
            ],
          ),
          content: Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: KprimaryText),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                _isDialogShowing = false;
              },
              child: Text(
                S.of(context).ok,
                style: const TextStyle(color: KprimaryColor),
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _handlePaymentCallback(String url) async {
    if (_isPaymentCompleted) return;
    try {
      final uri = Uri.parse(url);
      bool isPaymentSuccess =
          uri.path.contains('/success') || url.contains('success=true');
      if (isPaymentSuccess) {
        _isPaymentCompleted = true;
        await _closeWebViewAndShowResult(
          true,
          S.of(context).paymentSuccess,
          goToHome: true,
        );
        return;
      }

      bool isPaymentFailed =
          uri.path.contains('/fail') ||
              uri.path.contains('/cancel') ||
              url.contains('success=false');
      if (isPaymentFailed && !_isPaymentCompleted) {
        _isPaymentCompleted = true;
        await _closeWebViewAndShowResult(
          false,
          S.of(context).paymentFailed,
          stayOnCreatePost: true,
        );
      }
    } catch (e) {
      if (mounted && !_isPaymentCompleted) {
        _isPaymentCompleted = true;
        await _closeWebViewAndShowResult(
          false,
          S.of(context).errorOccurred,
          stayOnCreatePost: true,
        );
      }
    }
  }

  Future<void> _closeWebViewAndShowResult(
      bool isSuccess,
      String message, {
        bool isPending = false,
        bool goToHome = false,
        bool stayOnCreatePost = false,
      }) async {
    if (mounted) {
      setState(() {
        _showWebView = false;
        _isProcessingPayment = false;
        _checkoutUrlDynamic = null;
      });
      await _showCustomDialog(
        message: message,
        isSuccess: isSuccess,
        isPending: isPending,
      );
      if (mounted && goToHome && isSuccess) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    }
  }

  Future<int?> _createAd() async {
    try {
      final formData = FormData();

      final String productName = nameController.text.trim();
      final double productPriceValue = double.tryParse(priceController.text) ?? 0.0;
      final double discountValue = double.tryParse(discountController.text) ?? 0.0;

      if (discountValue > 100) {
        _showResultDialog(
          title: S.of(context).error,
          content: 'الخصم لا يمكن أن يتجاوز 100%',
          icon: Icons.error_outline,
          iconColor: const Color(0xffDD0C0C),
          confirmText: S.of(context).ok,
        );
        return null;
      }

      final String productDescription = descriptionController.text.trim();

      final double priceAfterDiscount = productPriceValue - (productPriceValue * discountValue / 100);

      formData.fields.add(MapEntry('name', productName));
      formData.fields.add(MapEntry('price', productPriceValue.toString()));
      formData.fields.add(MapEntry('price_after_discount', priceAfterDiscount.toString()));
      formData.fields.add(MapEntry('discount', discountValue.toString()));
      formData.fields.add(MapEntry('description', productDescription));
      formData.fields.add(MapEntry('platform', 'flutter'));

      _updateLinkFieldsFromSocialLinks();

      if ((_linkInsta ?? '').isNotEmpty)
        formData.fields.add(MapEntry('linkInsta', _linkInsta!));
      if ((_linkWhatsapp ?? '').isNotEmpty)
        formData.fields.add(MapEntry('linkWhatsapp', _linkWhatsapp!));
      if ((_linkSnab ?? '').isNotEmpty)
        formData.fields.add(MapEntry('linkSnab', _linkSnab!));
      if ((_linkFacebook ?? '').isNotEmpty)
        formData.fields.add(MapEntry('linkFacebook', _linkFacebook!));

      for (int i = 0; i < selectedImages.length; i++) {
        final image = selectedImages[i];
        dynamic imageData;
        if (image is Map && image.containsKey('data')) {
          imageData = image['data'];
        } else {
          imageData = image;
        }

        if (imageData is String) continue;
        try {
          final multipartFile = await _createMultipartFile(
            imageData,
            'images[$i]',
          );
          formData.files.add(MapEntry('images[$i]', multipartFile));
        } catch (_) {}
      }

      final response = await _dio.post(
        '/user/products/create-ad',
        data: formData,
        options: Options(
          headers: {'Accept': 'application/json'},
          validateStatus: (status) => status != null && status < 500,
          receiveTimeout: const Duration(seconds: 90),
        ),
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        if (response.data['status'] == 200 && response.data['data'] != null) {
          final int adId = response.data['data']['id'];
          return adId;
        } else {
          String errorMsg =
              response.data['message'] ?? S.of(context).somethingWentWrong;
          if (response.data['errors'] != null) {
            final errors = response.data['errors'] as Map;
            final errorMessages = errors.values
                .map((e) => e.toString())
                .join('\n');
            errorMsg = errorMessages;
          }
          await _showCustomDialog(message: errorMsg, isSuccess: false);
          return null;
        }
      } else {
        final errorMsg =
            response.data['message'] ?? S.of(context).somethingWentWrong;
        await _showCustomDialog(message: errorMsg, isSuccess: false);
        return null;
      }
    } catch (e) {
      String errorMessage = S.of(context).somethingWentWrong;
      if (e is DioException) {
        if (e.response != null) {
          errorMessage =
              e.response?.data['message']?.toString() ?? errorMessage;
        } else if (e.type == DioExceptionType.connectionTimeout) {
          errorMessage = S.of(context).connectionTimeout;
        }
      }
      await _showCustomDialog(message: errorMessage, isSuccess: false);
      return null;
    }
  }

  Future<String?> _requestPaymentUrl(int adId) async {
    try {
      // Reset states before requesting
      if (mounted) {
        setState(() {
          _isProcessingPayment = true;
          _showWebView = false; // Don't show WebView yet
        });
      }

      final response = await _dio.post(
        '/user/products/pay-product-ad',
        data: {'ads_id': adId},
        options: Options(headers: {'Accept': 'application/json'}),
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        final checkoutUrlObject = response.data['data']?['checkout_url'];
        String? checkoutUrl;

        if (checkoutUrlObject is Map) {
          checkoutUrl = checkoutUrlObject['checkout_url']?.toString();
        } else if (checkoutUrlObject is String) {
          checkoutUrl = checkoutUrlObject;
        }

        if (checkoutUrl != null && checkoutUrl.isNotEmpty) {
          return checkoutUrl;
        } else {
          if (mounted) {
            setState(() => _isProcessingPayment = false);
            await _showCustomDialog(
              message: 'Checkout URL not received from server',
              isSuccess: false,
            );
          }
          return null;
        }
      } else {
        if (mounted) {
          setState(() => _isProcessingPayment = false);
          final errorMsg = response.data['message'] ?? S.of(context).somethingWentWrong;
          await _showCustomDialog(message: errorMsg, isSuccess: false);
        }
        return null;
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isProcessingPayment = false);
        String errorMessage = S.of(context).somethingWentWrong;
        if (e is DioException) {
          if (e.response != null) {
            errorMessage = e.response?.data['message']?.toString() ??
                e.response?.data['data']?.toString() ??
                errorMessage;
          } else if (e.type == DioExceptionType.connectionTimeout) {
            errorMessage = S.of(context).connectionTimeout;
          }
        }
        await _showCustomDialog(message: errorMessage, isSuccess: false);
      }
      return null;
    }
  }
  Future<void> _createAdAndGetPaymentUrl() async {
    if (_isSubmitting || _isProcessingPayment || _isDialogShowing) return;
    if (!_validateForm()) return;

    setState(() => _isSubmitting = true);

    if (widget.isEditing) {
      await _updateAd();
      setState(() => _isSubmitting = false);
      return;
    }

    final int? adId = await _createAd();

    if (adId == null) {
      setState(() => _isSubmitting = false);
      return;
    }

    _currentAdId = adId.toString();

    final String? paymentUrl = await _requestPaymentUrl(adId);

    if (paymentUrl == null) {
      setState(() => _isSubmitting = false);
      return;
    }

    // Only show WebView after we have the URL
    setState(() {
      _checkoutUrlDynamic = paymentUrl;
      _showWebView = true;
      _isSubmitting = false;
      // _isProcessingPayment remains true until page loads
      _isPaymentCompleted = false;
    });
  }

  bool _validateForm() {
    final s = S.of(context);
    bool isValid = true;

    if (nameController.text.trim().isEmpty) {
      setState(() => _nameError = s.nameRequired);
      isValid = false;
    } else {
      setState(() => _nameError = null);
    }

    if (priceController.text.trim().isEmpty) {
      setState(() => _priceError = s.priceRequired);
      isValid = false;
    } else {
      final priceValue = double.tryParse(priceController.text);
      if (priceValue == null || priceValue <= 0) {
        setState(() => _priceError = s.enterValidPrice);
        isValid = false;
      } else {
        setState(() => _priceError = null);
      }
    }

    if (discountController.text.trim().isNotEmpty) {
      final discountValue = double.tryParse(discountController.text);
      if (discountValue != null && discountValue > 100) {
        setState(() => _discountError = s.enterValidDiscount);
        isValid = false;
      } else {
        setState(() => _discountError = null);
      }
    }

    if (descriptionController.text.trim().isEmpty) {
      setState(() => _descriptionError = s.descriptionRequired);
      isValid = false;
    } else {
      setState(() => _descriptionError = null);
    }

    if (selectedImages.isEmpty) {
      setState(() => _imagesError = s.imageRequired);
      isValid = false;
    } else {
      setState(() => _imagesError = null);
    }

    return isValid;
  }

  String _cleanNumberInput(String input) =>
      input.replaceAll(RegExp(r'[^0-9.]'), '');
  String _cleanPriceInput(String input) {
    String cleaned = input.replaceAll(RegExp(r'[^0-9.]'), '');
    final dotCount = cleaned.split('.').length - 1;
    if (dotCount > 1) {
      final parts = cleaned.split('.');
      cleaned = '${parts[0]}.${parts.sublist(1).join('')}';
    }
    if (cleaned.startsWith('.')) {
      cleaned = '0$cleaned';
    }
    if (cleaned.contains('.')) {
      final parts = cleaned.split('.');
      String integerPart = parts[0];
      String decimalPart = parts.length > 1 ? parts[1] : '';
      if (integerPart.length > 6) {
        integerPart = integerPart.substring(0, 6);
      }
      if (decimalPart.length > 2) {
        decimalPart = decimalPart.substring(0, 2);
      }
      cleaned = integerPart + (decimalPart.isNotEmpty ? '.$decimalPart' : '');
    } else {
      if (cleaned.length > 6) {
        cleaned = cleaned.substring(0, 6);
      }
    }

    return cleaned;
  }

  ImageProvider _imageProviderForItem(dynamic imgItem) {
    if (imgItem is Map) {
      if (imgItem['data'] != null) {
        if (kIsWeb && imgItem['data'] is Uint8List) {
          return MemoryImage(imgItem['data']);
        }
        if (imgItem['data'] is File) return FileImage(imgItem['data']);
      }
      final url = imgItem['url']?.toString();
      if (url != null && url.isNotEmpty) return NetworkImage(url);
    }
    if (kIsWeb && imgItem is Uint8List) return MemoryImage(imgItem);
    if (imgItem is File) return FileImage(imgItem);
    if (imgItem is String) return NetworkImage(imgItem);
    return const AssetImage('Assets/fallback_image.png');
  }

  Widget customField(
      String label,
      TextEditingController controller, {
        String? hint,
        Widget? suffix,
        String? errorText,
        bool isPrice = false,
      }) {
    final w = MediaQuery.of(context).size.width;
    final h = MediaQuery.of(context).size.height;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: w * 0.04,
          child: Text(
            label,
            style: TextStyle(
              color: KprimaryText,
              fontSize: w * 0.035,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        SizedBox(height: h * 0.01),
        Container(
          height: w * 0.12,
          decoration: BoxDecoration(
            color: const Color(0xffFAFAFA),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: errorText != null
                  ? const Color(0xffDD0C0C)
                  : const Color(0xffE9E9E9),
              width: 1.5,
            ),
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: w * 0.04),
            child: TextField(
              controller: controller,
              keyboardType: isPrice
                  ? const TextInputType.numberWithOptions(decimal: true)
                  : TextInputType.text,
              style: TextStyle(
                fontSize: w * 0.03,
                color: KprimaryText,
                fontWeight: FontWeight.bold,
              ),
              decoration: InputDecoration(
                hintText: hint ?? label,
                hintStyle: TextStyle(
                  color: Colors.grey.shade600,
                  fontSize: w * 0.03,
                  fontWeight: FontWeight.bold,
                ),
                border: InputBorder.none,
                suffix: suffix,
              ),
              onChanged: (value) {
                if (label == S.of(context).productName) {
                  setState(() => _nameError = null);
                } else if (label == S.of(context).price) {
                  String processedValue = _cleanPriceInput(value);
                  if (processedValue != value) {
                    controller.text = processedValue;
                    controller.selection = TextSelection.collapsed(offset: processedValue.length);
                  }
                  setState(() => _priceError = null);
                } else if (label == S.of(context).discount) {
                  String processedValue = _cleanNumberInput(value);
                  if (processedValue != value) {
                    controller.text = processedValue;
                    controller.selection = TextSelection.collapsed(offset: processedValue.length);
                  }
                  if (controller.text.isNotEmpty) {
                    final discountValue = double.tryParse(controller.text);
                    if (discountValue != null && discountValue > 100) {
                      controller.text = '100';
                      controller.selection = TextSelection.collapsed(offset: controller.text.length);
                      setState(() => _discountError = S.of(context).enterValidDiscount);
                    } else {
                      setState(() => _discountError = null);
                    }
                  } else {
                    setState(() => _discountError = null);
                  }
                }
              },
            ),
          ),
        ),
        Container(
          height: h * 0.02,
          margin: EdgeInsets.only(top: h * 0.005),
          child: errorText != null
              ? Text(
            errorText,
            style: TextStyle(
              color: const Color(0xffDD0C0C),
              fontSize: w * 0.03,
            ),
          )
              : const SizedBox.shrink(),
        ),
      ],
    );
  }

  Widget descriptionField(String label, TextEditingController controller) {
    final w = MediaQuery.of(context).size.width;
    final h = MediaQuery.of(context).size.height;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: w * 0.04,
          child: Text(
            label,
            style: TextStyle(
              color: KprimaryText,
              fontSize: w * 0.035,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        SizedBox(height: h * 0.01),
        Container(
          height: h * 0.15,
          decoration: BoxDecoration(
            color: const Color(0xffFAFAFA),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: const Color(0xffE9E9E9),
              width: 1.5,
            ),
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: w * 0.04,
              vertical: w * 0.03,
            ),
            child: TextField(
              controller: controller,
              maxLines: 5,
              style: TextStyle(
                fontSize: w * 0.03,
                color: KprimaryText,
                fontWeight: FontWeight.bold,
              ),
              decoration: InputDecoration(
                hintText: S.of(context).writeDescription,
                hintStyle: TextStyle(
                  color: Colors.grey.shade600,
                  fontSize: w * 0.03,
                  fontWeight: FontWeight.bold,
                ),
                border: InputBorder.none,
              ),
              onChanged: (value) {
                if (value.trim().isNotEmpty)
                  setState(() => _descriptionError = null);
              },
            ),
          ),
        ),
        Container(
          height: h * 0.02,
          margin: EdgeInsets.only(top: h * 0.005),
          child: _descriptionError != null
              ? Text(
            _descriptionError!,
            style: TextStyle(
              color: const Color(0xffDD0C0C),
              fontSize: w * 0.03,
            ),
          )
              : const SizedBox.shrink(),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final w = MediaQuery.of(context).size.width;
    final h = MediaQuery.of(context).size.height;

    return WillPopScope(
      onWillPop: () async {
        if (_showWebView) {
          _showCancelPaymentDialog();
          return false;
        }
        return true;
      },
      child: Scaffold(
        backgroundColor: const Color(0xfffafafa),
        appBar: _showWebView
            ? null
            : CustomAppBar(title: widget.isEditing ? s.editAd : s.addAd),
        body: Stack(
          children: [
            if (!_showWebView)
              SingleChildScrollView(
                padding: EdgeInsets.symmetric(
                  horizontal: w * 0.05,
                  vertical: h * 0.02,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    customField(
                      s.productName,
                      nameController,
                      hint: s.productName,
                      errorText: _nameError,
                    ),
                    SizedBox(height: h * 0.02),
                    Row(
                      children: [
                        Expanded(
                          child: customField(
                            s.price,
                            priceController,
                            hint: s.enterPrice,
                            errorText: _priceError,
                            isPrice: true,
                          ),
                        ),
                        SizedBox(width: w * 0.04),
                        Expanded(
                          child: customField(
                            s.discount,
                            discountController,
                            hint: s.enterDiscount,
                            suffix: Text(
                              "%",
                              style: TextStyle(
                                color: Colors.black,
                                fontWeight: FontWeight.bold,
                                fontSize: w * 0.03,
                              ),
                            ),
                            errorText: _discountError,
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: h * 0.02),
                    descriptionField(
                      s.productDescription,
                      descriptionController,
                    ),
                    SizedBox(height: h * 0.02),
                    Text(
                      s.socialLinks,
                      style: TextStyle(
                        color: KprimaryText,
                        fontSize: w * 0.035,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: h * 0.01),
                    Column(
                      children: socialLinks
                          .map(
                            (link) => Container(
                          margin: EdgeInsets.only(bottom: h * 0.01),
                          padding: EdgeInsets.symmetric(
                            horizontal: w * 0.03,
                          ),
                          height: w * 0.12,
                          decoration: BoxDecoration(
                            color: const Color(0xffFAFAFA),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: const Color(0xffE9E9E9),
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(link['icon'], color: link['color']),
                              SizedBox(width: w * 0.03),
                              Expanded(
                                child: Text(
                                  link['url'],
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: w * 0.03,
                                    color: KprimaryText,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              IconButton(
                                onPressed: () {
                                  _removeSocialLink(
                                    socialLinks.indexOf(link),
                                  );
                                },
                                icon: const Icon(
                                  Icons.close,
                                  color: Color(0xffDD0C0C),
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                          .toList(),
                    ),
                    if (socialLinks.length < 4)
                      Column(
                        children: [
                          SizedBox(
                            height: w * 0.12,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: const Color(0xffFAFAFA),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: _socialLinkError
                                      ? const Color(0xffDD0C0C)
                                      : const Color(0xffE9E9E9),
                                  width: 1.5,
                                ),
                              ),
                              child: TextField(
                                controller: socialLinkController,
                                onSubmitted: (value) {
                                  final trimmedValue = normalizeLink(value);
                                  if (trimmedValue.isEmpty) {
                                    setState(() => _socialLinkError = false);
                                    return;
                                  }
                                  final platform = detectPlatform(trimmedValue);
                                  if (platform == null) {
                                    setState(() => _socialLinkError = true);
                                    socialLinkController.clear();
                                    return;
                                  }
                                  final platformName =
                                      platform['name']
                                          ?.toString()
                                          .toLowerCase() ??
                                          '';
                                  socialLinks.removeWhere((link) {
                                    final oldUrl =
                                        link['url']?.toString() ?? '';
                                    final oldPlatform = detectPlatform(oldUrl);
                                    final oldName =
                                        oldPlatform?['name']
                                            ?.toString()
                                            .toLowerCase() ??
                                            '';
                                    return oldName == platformName;
                                  });
                                  if (platformName.contains('instagram'))
                                    _linkInsta = trimmedValue;
                                  else if (platformName.contains('whatsapp'))
                                    _linkWhatsapp = trimmedValue;
                                  else if (platformName.contains('snapchat'))
                                    _linkSnab = trimmedValue;
                                  else if (platformName.contains('facebook'))
                                    _linkFacebook = trimmedValue;
                                  setState(() {
                                    socialLinks.add({
                                      'url': trimmedValue,
                                      'icon': platform['icon'] ?? Icons.link,
                                      'color': platform['color'] ?? Colors.grey,
                                    });
                                    socialLinkController.clear();
                                    _socialLinkError = false;
                                  });
                                },
                                style: TextStyle(
                                  fontSize: w * 0.03,
                                  color: KprimaryText,
                                  fontWeight: FontWeight.bold,
                                ),
                                decoration: InputDecoration(
                                  hintText: s.enterSocialLink,
                                  hintStyle: TextStyle(
                                    fontSize: w * 0.03,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.grey.shade600,
                                  ),
                                  border: InputBorder.none,
                                  contentPadding: EdgeInsets.symmetric(
                                    vertical: w * 0.035,
                                    horizontal: w * 0.035,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Container(
                            height: h * 0.02,
                            margin: EdgeInsets.only(top: h * 0.005),
                            child: _socialLinkError
                                ? Text(
                              'Facebook, Instagram, WhatsApp, Snapchat',
                              style: TextStyle(
                                color: const Color(0xffDD0C0C),
                                fontSize: w * 0.03,
                              ),
                            )
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ),
                    SizedBox(height: h * 0.02),
                    SizedBox(
                      height: w * 0.04,
                      child: Text(
                        s.imagesMax10,
                        style: TextStyle(
                          color: KprimaryText,
                          fontSize: w * 0.035,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    SizedBox(height: h * 0.01),
                    Container(
                      width: double.infinity,
                      height: w * 0.36,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: _imagesError != null
                              ? const Color(0xffDD0C0C)
                              : Colors.grey.shade200,
                          width: 1.5,
                        ),
                      ),
                      child: selectedImages.isEmpty
                          ? GestureDetector(
                        onTap: _pickImages,
                        child: Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.cloud_upload_outlined,
                                size: w * 0.05,
                                color: Colors.grey,
                              ),
                              SizedBox(height: h * 0.01),
                              Text(
                                s.addImages,
                                style: TextStyle(
                                  color: Colors.grey,
                                  fontSize: w * 0.03,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                          : Column(
                        children: [
                          Expanded(
                            child: GridView.builder(
                              physics:
                              const NeverScrollableScrollPhysics(),
                              gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 5,
                                crossAxisSpacing: w * 0.02,
                                mainAxisSpacing: w * 0.02,
                                childAspectRatio: 1.0,
                              ),
                              itemCount:
                              selectedImages.length +
                                  (selectedImages.length < 10 ? 1 : 0),
                              itemBuilder: (context, index) {
                                if (index == selectedImages.length &&
                                    selectedImages.length < 10) {
                                  return GestureDetector(
                                    onTap: _pickImages,
                                    child: Container(
                                      decoration: BoxDecoration(
                                        borderRadius:
                                        BorderRadius.circular(8),
                                        border: Border.all(
                                          color: Colors.grey.shade300,
                                        ),
                                      ),
                                      child: Center(
                                        child: Icon(
                                          Icons.add,
                                          color: Colors.grey,
                                          size: w * 0.05,
                                        ),
                                      ),
                                    ),
                                  );
                                }
                                final imgItem = selectedImages[index];
                                return Stack(
                                  children: [
                                    Container(
                                      decoration: BoxDecoration(
                                        borderRadius:
                                        BorderRadius.circular(8),
                                        image: DecorationImage(
                                          image: _imageProviderForItem(
                                            imgItem,
                                          ),
                                          fit: BoxFit.cover,
                                        ),
                                      ),
                                    ),
                                    Positioned(
                                      top: 5,
                                      right: 5,
                                      child: GestureDetector(
                                        onTap: () => _removeImage(index),
                                        child: Container(
                                          decoration: const BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: Color(0xffDD0C0C),
                                          ),
                                          child: Icon(
                                            Icons.close,
                                            color: Colors.white,
                                            size: w * 0.04,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      height: h * 0.02,
                      margin: EdgeInsets.only(top: h * 0.005),
                      child: _imagesError != null
                          ? Text(
                        _imagesError!,
                        style: TextStyle(
                          color: const Color(0xffDD0C0C),
                          fontSize: w * 0.03,
                        ),
                      )
                          : const SizedBox.shrink(),
                    ),
                    SizedBox(height: h * 0.02),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed:
                        (_isSubmitting ||
                            _isProcessingPayment ||
                            _isDialogShowing)
                            ? null
                            : () {
                          if (_validateForm())
                            _createAdAndGetPaymentUrl();
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor:
                          (_isSubmitting ||
                              _isProcessingPayment ||
                              _isDialogShowing)
                              ? Colors.grey
                              : KprimaryColor,
                        ),
                        child: _isSubmitting || _isProcessingPayment
                            ? SizedBox(
                          width: w * 0.05,
                          height: w * 0.05,
                          child: const CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                            : Text(
                          widget.isEditing ? s.saveChanges : s.postAd,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: w * 0.035,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                    SizedBox(height: h * 0.03),
                  ],
                ),
              ),
            if (_showWebView)
              Container(
                color: Colors.white,
                child: Column(
                  children: [
                    Expanded(
                      child: Stack(
                        children: [
                          _buildInAppWebView(),
                          if (_isProcessingPayment)
                            Container(
                              color: Colors.black.withOpacity(0.3),
                              child: Center(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const CircularProgressIndicator(
                                      valueColor: AlwaysStoppedAnimation<Color>(
                                        KprimaryColor,
                                      ),
                                    ),
                                    const SizedBox(height: 16),
                                    Text(
                                      S.of(context).loadingPaymentPage,
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: w * 0.04,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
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

  Widget _buildInAppWebView() {
    if (_checkoutUrlDynamic == null) {
      return const Center(child: CircularProgressIndicator());
    }

    return InAppWebView(
      initialUrlRequest: URLRequest(url: WebUri(_checkoutUrlDynamic!)),
      initialOptions: InAppWebViewGroupOptions(
        crossPlatform: InAppWebViewOptions(
          javaScriptEnabled: true,
          // Add this to better handle page loading
          useOnLoadResource: true,
        ),
        android: AndroidInAppWebViewOptions(
          mixedContentMode: AndroidMixedContentMode.MIXED_CONTENT_ALWAYS_ALLOW,
        ),
      ),
      onLoadStart: (controller, url) async {
        // Keep showing loading indicator
        setState(() {
          _isProcessingPayment = true;
        });
        if (url != null) await _handlePaymentCallback(url.toString());
      },
      onLoadStop: (controller, url) async {
        // HIDE loading indicator when page loads completely
        if (mounted) {
          setState(() {
            _isProcessingPayment = false;
          });
        }
        if (url != null) await _handlePaymentCallback(url.toString());
      },
      // Add this to handle any errors during loading
      onLoadError: (controller, url, code, message) {
        if (mounted) {
          setState(() {
            _isProcessingPayment = false;
          });
          _showCustomDialog(
            message: 'Failed to load payment page: $message',
            isSuccess: false,
          );
        }
      },
      // Add this to handle HTTP errors
      onReceivedHttpError: (controller, request, errorResponse) {
        if (mounted) {
          setState(() {
            _isProcessingPayment = false;
          });
        }
      },
    );
  }

  void _showCancelPaymentDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Text(
          S.of(context).confirm,
          style: const TextStyle(
            color: KprimaryText,
            fontWeight: FontWeight.bold,
          ),
        ),
        content: Text(
          S.of(context).cancelPaymentConfirm,
          style: const TextStyle(color: KprimaryText),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              S.of(context).no,
              style: const TextStyle(color: KprimaryText),
            ),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              if (mounted) {
                setState(() {
                  _showWebView = false;
                  _isProcessingPayment = false;
                  _checkoutUrlDynamic = null;
                  _isPaymentCompleted = true;
                });
                _showCustomDialog(
                  message: S.of(context).paymentFailed,
                  isSuccess: false,
                );
              }
            },
            child: Text(
              S.of(context).yes,
              style: const TextStyle(color: Colors.red),
            ),
          ),
        ],
      ),
    );
  }
}