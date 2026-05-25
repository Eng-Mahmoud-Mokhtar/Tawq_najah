import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:shimmer/shimmer.dart';
import '../../../../../../../Core/Services/api_constants.dart';
import '../../../../../../../Core/Widgets/buildImageError.dart';
import '../../../../../../../Core/utiles/Colors.dart';
import '../../../../../../../generated/l10n.dart';

class RelatedCard extends StatelessWidget {
  final Map<String, dynamic> ad;
  final VoidCallback onTap;

  const RelatedCard({
    super.key,
    required this.ad,
    required this.onTap,
  });

  // ==================== دوال معالجة الصور (المضافة لحل المشكلة) ====================

  /// استخراج رابط الصورة من أي صيغة كانت (نص أو Map أو List)
  String? _extractImageUrl(dynamic imageData) {
    if (imageData == null) return null;

    // الحالة 1: String مباشر
    if (imageData is String) {
      final trimmed = imageData.trim();
      if (trimmed.isEmpty) return null;

      // إذا كان النص على شكل {id: 296, url: https://...}
      if (trimmed.startsWith('{') && trimmed.contains('url:')) {
        final regex = RegExp(r'url:\s*([^}\s]+)');
        final match = regex.firstMatch(trimmed);
        if (match != null) {
          final extractedUrl = match.group(1);
          if (extractedUrl != null && extractedUrl.isNotEmpty) {
            return extractedUrl;
          }
        }
      }

      // إذا كان الرابط مباشراً
      return trimmed;
    }

    // الحالة 2: Map حقيقي
    if (imageData is Map) {
      if (imageData.containsKey('url')) {
        final url = imageData['url'];
        if (url is String && url.isNotEmpty) return url;
      }
      if (imageData.containsKey('image')) {
        final image = imageData['image'];
        if (image is String && image.isNotEmpty) return image;
      }
      if (imageData.containsKey('path')) {
        final path = imageData['path'];
        if (path is String && path.isNotEmpty) return path;
      }
    }

    // الحالة 3: List
    if (imageData is List && imageData.isNotEmpty) {
      return _extractImageUrl(imageData.first);
    }

    return null;
  }

  /// بناء رابط الصورة الكامل
  String _buildFullImageUrl(String path) {
    String cleanPath = path.trim();

    // إذا كان الرابط كاملاً
    if (cleanPath.startsWith('http://') || cleanPath.startsWith('https://')) {
      return cleanPath;
    }

    // الحصول على baseUrl
    String baseUrl = ApiConstants.baseUrl;
    while (baseUrl.endsWith('/')) {
      baseUrl = baseUrl.substring(0, baseUrl.length - 1);
    }

    while (cleanPath.startsWith('/')) {
      cleanPath = cleanPath.substring(1);
    }

    return '$baseUrl/$cleanPath';
  }

  /// الحصول على رابط الصورة الأولى من بيانات المنتج
  String? _getFirstImageUrl() {
    final imagesData = ad['images'] ?? ad['image'] ?? ad['main_image'];
    final extractedUrl = _extractImageUrl(imagesData);
    if (extractedUrl != null && extractedUrl.isNotEmpty) {
      return _buildFullImageUrl(extractedUrl);
    }
    return null;
  }
  // ==================== نهاية دوال معالجة الصور ====================

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;
    final cardHeight = screenHeight * 0.3;
    final cardWidth = cardHeight * 0.65;

    // ==================== معالجة العملة ====================
    final String currency;
    if (ad['currency_type'] != null &&
        ad['currency_type'].toString().isNotEmpty) {
      currency = ad['currency_type'].toString();
    } else if (ad['currency'] != null &&
        ad['currency'].toString().isNotEmpty) {
      currency = ad['currency'].toString();
    } else if (ad['currencyType'] != null &&
        ad['currencyType'].toString().isNotEmpty) {
      currency = ad['currencyType'].toString();
    } else {
      currency = S.of(context).SYP;
    }

    // ==================== معالجة الأسعار ====================
    double getSafePrice(dynamic priceValue) {
      if (priceValue == null) return 0;
      if (priceValue is num) return priceValue.toDouble();
      if (priceValue is String) return double.tryParse(priceValue) ?? 0;
      return 0;
    }

    final priceAfterDiscount = getSafePrice(ad['priceAfterDiscount']);
    final originalPrice = getSafePrice(ad['price']);
    final discount = getSafePrice(ad['discount']);

    double finalPrice = priceAfterDiscount;
    if (finalPrice == 0 && discount > 0 && originalPrice > 0) {
      finalPrice = originalPrice - (originalPrice * discount / 100);
    }
    if (finalPrice == 0) {
      finalPrice = originalPrice;
    }

    final hasValidDiscount = discount > 0 && originalPrice > finalPrice;

    // تنسيق الأسعار
    String formatPrice(double price) {
      if (price == price.toInt()) {
        return price.toInt().toString();
      }
      return price.toStringAsFixed(2);
    }

    final formattedPrice = formatPrice(finalPrice);
    final formattedOriginalPrice = formatPrice(originalPrice);
    final formattedDiscount = formatPrice(discount);

    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: cardWidth,
        height: cardHeight,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(cardWidth * 0.05),
          boxShadow: [
            BoxShadow(
              color: Colors.grey.withOpacity(0.2),
              blurRadius: 5,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              flex: 2,
              child: ClipRRect(
                borderRadius: BorderRadius.vertical(
                  top: Radius.circular(cardWidth * 0.05),
                ),
                child: _buildImageSection(
                  cardWidth,
                  cardHeight,
                  context,
                ),
              ),
            ),
            Expanded(
              flex: 1,
              child: Padding(
                padding: EdgeInsets.all(cardWidth * 0.08),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisAlignment: MainAxisAlignment.center,
                  textDirection: TextDirection.rtl,
                  children: [
                    Container(
                      width: double.infinity,
                      alignment: Alignment.centerRight,
                      child: Text(
                        ad['name']?.toString() ??
                            S.of(context).unknown,
                        style: TextStyle(
                          fontSize: cardHeight * 0.05,
                          fontWeight: FontWeight.bold,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    SizedBox(height: cardHeight * 0.01),
                    Container(
                      width: double.infinity,
                      alignment: Alignment.centerRight,
                      child: Text(
                        ad['description']?.toString() ??
                            S.of(context).noDescription,
                        style: TextStyle(
                          fontSize: cardHeight * 0.045,
                          color: Colors.grey[700],
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    SizedBox(height: cardHeight * 0.015),
                    // ==================== عرض السعر مع الخصم ====================
                    SizedBox(
                      width: double.infinity,
                      child: Directionality(
                        textDirection: TextDirection.rtl,
                        child: hasValidDiscount
                            ? Row(
                          mainAxisAlignment: MainAxisAlignment.start,
                          children: [
                            Text(
                              "$formattedPrice $currency",
                              style: TextStyle(
                                fontSize: cardHeight * 0.05,
                                fontWeight: FontWeight.bold,
                                color: const Color(0xffFF580E),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              formattedOriginalPrice,
                              style: TextStyle(
                                fontSize: cardHeight * 0.04,
                                color: Colors.grey,
                                decoration: TextDecoration.lineThrough,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              "$formattedDiscount%",
                              style: TextStyle(
                                fontSize: cardHeight * 0.04,
                                color: KprimaryColor,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        )
                            : Text(
                          "$formattedPrice $currency",
                          style: TextStyle(
                            fontSize: cardHeight * 0.05,
                            fontWeight: FontWeight.bold,
                            color: const Color(0xffFF580E),
                          ),
                        ),
                      ),
                    )
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildImageSection(
      double cardWidth,
      double cardHeight,
      BuildContext context,
      ) {
    final imageUrl = _getFirstImageUrl();

    if (imageUrl == null || imageUrl.isEmpty) {
      return buildImageErrorPlaceholder(
          context, cardWidth, cardHeight);
    }

    return CachedNetworkImage(
      imageUrl: imageUrl,
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      cacheKey: 'related_card_${ad['id']}_${imageUrl.hashCode}',
      placeholder: (context, url) => Shimmer.fromColors(
        baseColor: Colors.grey[300]!,
        highlightColor: Colors.grey[100]!,
        child: Container(
          width: double.infinity,
          height: double.infinity,
          color: Colors.grey[300],
        ),
      ),
      errorWidget: (context, url, error) =>
          buildImageErrorPlaceholder(
              context, cardWidth, cardHeight),
    );
  }
}