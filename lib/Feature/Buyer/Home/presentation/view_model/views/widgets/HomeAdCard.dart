import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shimmer/shimmer.dart';
import 'package:tawqalnajah/Feature/Buyer/Product/presentation/view_model/cart_cubit.dart';
import 'package:tawqalnajah/Feature/Buyer/Product/presentation/view_model/favorite_cubit.dart';
import 'package:tawqalnajah/generated/l10n.dart';
import '../../../../../../../Core/Services/api_constants.dart';
import '../../../../../../../Core/Widgets/buildImageError.dart';
import '../../../../../Product/Data/Models/ProductModel.dart';

class HomeAdCard extends StatefulWidget {
  final ProductModel product;
  final VoidCallback onTap;
  final Function(bool)? onFavoriteChanged;

  const HomeAdCard({
    super.key,
    required this.product,
    required this.onTap,
    this.onFavoriteChanged,
  });

  @override
  State<HomeAdCard> createState() => _HomeAdCardState();
}

class _HomeAdCardState extends State<HomeAdCard> {
  bool _isAddingToCart = false;
  bool _isTogglingFavorite = false;
  late double _cardHeight;
  late double _cardWidth;

  // ==================== دوال مساعدة لمعالجة الأسعار ====================
  double _getSafePrice(dynamic priceValue) {
    if (priceValue == null) return 0;
    if (priceValue is num) return priceValue.toDouble();
    if (priceValue is String) return double.tryParse(priceValue) ?? 0;
    return 0;
  }

  String _getSafeString(dynamic value) {
    if (value == null) return '';
    if (value is String) return value;
    return value.toString();
  }

  double _getProductOriginalPrice() {
    final originalPrice = _getSafePrice(widget.product.price);
    return originalPrice > 0 ? originalPrice : 0;
  }

  double _getProductDiscount() {
    final discount = _getSafePrice(widget.product.discount);
    return discount > 0 ? discount : 0;
  }

  double _getProductPriceAfterDiscount() {
    final priceAfterDiscount = _getSafePrice(widget.product.priceAfterDiscount);
    if (priceAfterDiscount > 0) {
      return priceAfterDiscount;
    }
    final originalPrice = _getProductOriginalPrice();
    final discount = _getProductDiscount();
    if (discount > 0 && originalPrice > 0) {
      return originalPrice - (originalPrice * discount / 100);
    }
    return originalPrice;
  }

  bool get _hasValidDiscount {
    final discount = _getProductDiscount();
    final originalPrice = _getProductOriginalPrice();
    final priceAfterDiscount = _getProductPriceAfterDiscount();
    return discount > 0 && originalPrice > priceAfterDiscount;
  }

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

  /// الحصول على رابط الصورة من المنتج
  String? _getProductImageUrl() {
    if (widget.product.images != null && widget.product.images!.isNotEmpty) {
      final firstImage = widget.product.images!.first;
      final extractedUrl = _extractImageUrl(firstImage);
      if (extractedUrl != null && extractedUrl.isNotEmpty) {
        return _buildFullImageUrl(extractedUrl);
      }
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
  }

  @override
  void didUpdateWidget(HomeAdCard oldWidget) {
    super.didUpdateWidget(oldWidget);
  }

  Future<void> _handleAddToCart() async {
    if (_isAddingToCart) return;

    final cartCubit = context.read<CartCubit>();

    setState(() {
      _isAddingToCart = true;
    });

    try {
      await cartCubit.toggleCartWithApi(
        widget.product.id,
        widget.product.toMap(),
      );
    } catch (e) {
      print('Cart error: $e');
    } finally {
      if (mounted) {
        setState(() {
          _isAddingToCart = false;
        });
      }
    }
  }

  Future<void> _toggleFavorite() async {
    if (_isTogglingFavorite) return;

    setState(() {
      _isTogglingFavorite = true;
    });

    try {
      final favoriteCubit = context.read<FavoriteCubit>();
      await favoriteCubit.toggleFavoriteWithApi(widget.product.id);

      if (widget.onFavoriteChanged != null && mounted) {
        final newFavoriteState = favoriteCubit.state.contains(widget.product.id);
        widget.onFavoriteChanged!(newFavoriteState);
      }
    } catch (e) {
      print('Favorite error: $e');
    } finally {
      if (mounted) {
        setState(() {
          _isTogglingFavorite = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;
    _cardHeight = screenHeight * 0.3;
    _cardWidth = _cardHeight * 0.65;
    final isOutOfStock = widget.product.status == "out of stock";

    final originalPrice = _getProductOriginalPrice();
    final discount = _getProductDiscount();
    final priceAfterDiscount = _getProductPriceAfterDiscount();
    final currency = _getSafeString(widget.product.currencyType);
    final hasValidDiscount = _hasValidDiscount;

    return GestureDetector(
      onTap: widget.onTap,
      child: Container(
        width: _cardWidth,
        height: _cardHeight,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(_cardWidth * 0.05),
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
              flex: 3,
              child: ClipRRect(
                borderRadius: BorderRadius.vertical(
                  top: Radius.circular(_cardWidth * 0.05),
                ),
                child: _buildImageSection(),
              ),
            ),
            Expanded(
              flex: 2,
              child: Padding(
                padding: EdgeInsets.all(_cardWidth * 0.04),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        mainAxisAlignment: MainAxisAlignment.start,
                        children: [
                          Container(
                            width: double.infinity,
                            alignment: Alignment.centerRight,
                            child: Text(
                              widget.product.name,
                              style: TextStyle(
                                fontSize: _cardHeight * 0.04,
                                fontWeight: FontWeight.bold,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textDirection: TextDirection.rtl,
                            ),
                          ),
                          SizedBox(height: _cardHeight * 0.01),
                          Container(
                            width: double.infinity,
                            alignment: Alignment.centerRight,
                            child: Text(
                              widget.product.description,
                              style: TextStyle(
                                fontSize: _cardHeight * 0.035,
                                color: Colors.grey[700],
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textDirection: TextDirection.rtl,
                            ),
                          ),
                          SizedBox(height: _cardHeight * 0.01),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.start,
                            children: [
                              Text(
                                "${priceAfterDiscount.toStringAsFixed(0)}  ${S.of(context).SYP}",
                                style: TextStyle(
                                  fontSize: _cardHeight * 0.04,
                                  fontWeight: FontWeight.bold,
                                  color: const Color(0xffFF580E),
                                ),
                                textDirection: TextDirection.rtl,
                              ),
                              if (hasValidDiscount) ...[
                                const SizedBox(width: 6),
                                Text(
                                  "${originalPrice.toStringAsFixed(0)} ",
                                  style: TextStyle(
                                    fontSize: _cardHeight * 0.03,
                                    color: Colors.grey[600],
                                    decoration: TextDecoration.lineThrough,
                                  ),
                                  textDirection: TextDirection.rtl,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  "${discount.toStringAsFixed(0)}%",
                                  style: TextStyle(
                                    fontSize: _cardHeight * 0.03,
                                    color: const Color(0xffFF580E),
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ],
                          ),
                          SizedBox(height: _cardHeight * 0.02),
                          BlocSelector<CartCubit, CartState, bool>(
                            selector: (cartState) =>
                                cartState.cartIds.contains(widget.product.id),
                            builder: (context, isInCart) {
                              return SizedBox(
                                width: double.infinity,
                                child: ElevatedButton(
                                  onPressed: (isOutOfStock || _isAddingToCart)
                                      ? null
                                      : _handleAddToCart,
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: isOutOfStock
                                        ? const Color.fromRGBO(128, 128, 128, 0.3)
                                        : _isAddingToCart
                                        ? Colors.grey.withOpacity(0.3)
                                        : isInCart
                                        ? Colors.grey.withOpacity(0.3)
                                        : const Color(0xffFF580E),
                                    minimumSize: Size(
                                      double.infinity,
                                      _cardHeight * 0.12,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(
                                        _cardWidth * 0.15,
                                      ),
                                    ),
                                  ),
                                  child: _isAddingToCart
                                      ? SizedBox(
                                    width: _cardHeight * 0.03,
                                    height: _cardHeight * 0.03,
                                    child: const CircularProgressIndicator(
                                      color: Colors.white,
                                      strokeWidth: 2,
                                    ),
                                  )
                                      : Text(
                                    isOutOfStock
                                        ? S.of(context).NotAvailable
                                        : isInCart
                                        ? S.of(context).addedToCart
                                        : S.of(context).AddtoCart,
                                    style: TextStyle(
                                      fontSize: _cardHeight * 0.035,
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                    ),
                                    textDirection: TextDirection.rtl,
                                  ),
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildImageSection() {
    final imageUrl = _getProductImageUrl();

    if (imageUrl == null || imageUrl.isEmpty) {
      return buildImageErrorPlaceholder(context, _cardWidth, _cardHeight);
    }

    return Stack(
      children: [
        CachedNetworkImage(
          imageUrl: imageUrl,
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
          cacheKey: 'product_image_${widget.product.id}_${imageUrl.hashCode}',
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
              buildImageErrorPlaceholder(context, _cardWidth, _cardHeight / 2),
        ),
        Positioned(
          top: _cardWidth * 0.05,
          left: _cardWidth * 0.05,
          child: BlocSelector<FavoriteCubit, Set<int>, bool>(
            selector: (favoriteState) =>
                favoriteState.contains(widget.product.id),
            builder: (context, isFavorite) {
              return GestureDetector(
                onTap: _isTogglingFavorite ? null : _toggleFavorite,
                child: Container(
                  padding: EdgeInsets.all(_cardWidth * 0.03),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.black.withOpacity(0.5),
                  ),
                  child: _isTogglingFavorite
                      ? SizedBox(
                    width: _cardWidth * 0.06,
                    height: _cardWidth * 0.06,
                    child: const CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 2,
                    ),
                  )
                      : Icon(
                    isFavorite ? Icons.favorite : Icons.favorite_border,
                    color: isFavorite
                        ? const Color(0xffFF580E)
                        : Colors.white,
                    size: _cardWidth * 0.1,
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  @override
  void dispose() {
    super.dispose();
  }
}