import 'dart:async';
import 'dart:convert';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shimmer/shimmer.dart';
import '../../../../../../Core/Services/api_constants.dart';
import '../../../../../../Core/Widgets/AppBar.dart';
import '../../../../../../Core/utiles/Colors.dart';
import '../../../../../../generated/l10n.dart';
import '../../../../Product/Data/Models/ProductModel.dart';
import '../../../../Product/presentation/view_model/cart_cubit.dart';
import '../../../../Product/presentation/view_model/favorite_cubit.dart';
import '../../../../Product/presentation/view_model/views/ProductDetailsPage.dart';
import '../filter_products_cubit.dart';
import 'Widgets/FilterBottomSheet.dart';

class CategoryPage extends StatefulWidget {
  final String apiName;
  final String displayName;
  final int categoryId;
  const CategoryPage({
    super.key,
    required this.apiName,
    required this.displayName,
    required this.categoryId,
  });
  @override
  State<CategoryPage> createState() => _CategoryPageState();
}

class _CategoryPageState extends State<CategoryPage> {
  final Dio _dio = Dio();
  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  bool _isLoading = true;
  bool _hasError = false;
  String _errorMessage = '';
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _searchController = TextEditingController();
  List<ProductModel> _filteredProducts = [];
  CancelToken _cancelToken = CancelToken();
  double _currentMinPrice = 0;
  double _currentMaxPrice = kFilterMaxPrice;
  bool _isFilterActive = false;
  bool _isSearchLoading = false;
  Timer? _searchDebounce;
  final FilterProductsCubit _filterCubit = FilterProductsCubit();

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

  String _formatPrice(double price) {
    if (price == price.toInt()) {
      return price.toInt().toString();
    }
    return price.toStringAsFixed(2);
  }

  double _getProductOriginalPrice(ProductModel product) {
    final originalPrice = _getSafePrice(product.price);
    return originalPrice > 0 ? originalPrice : 0;
  }

  double _getProductDiscount(ProductModel product) {
    final discount = _getSafePrice(product.discount);
    return discount > 0 ? discount : 0;
  }

  double _getProductPriceAfterDiscount(ProductModel product) {
    final priceAfterDiscount = _getSafePrice(product.priceAfterDiscount);
    if (priceAfterDiscount > 0) {
      return priceAfterDiscount;
    }
    final originalPrice = _getProductOriginalPrice(product);
    final discount = _getProductDiscount(product);
    if (discount > 0 && originalPrice > 0) {
      return originalPrice - (originalPrice * discount / 100);
    }
    return originalPrice;
  }

  bool _hasValidDiscount(ProductModel product) {
    final discount = _getProductDiscount(product);
    final originalPrice = _getProductOriginalPrice(product);
    final priceAfterDiscount = _getProductPriceAfterDiscount(product);
    return discount > 0 && originalPrice > priceAfterDiscount;
  }

  String _getProductCurrency(ProductModel product) {
    final currency = _getSafeString(product.currencyType);
    return currency.isNotEmpty ? currency : S.of(context).SYP;
  }

  // ==================== دوال معالجة الصور (الحل النهائي) ====================

  /// استخراج رابط الصورة من أي صيغة كانت
  String? _extractImageUrl(dynamic imageData) {
    debugPrint(
      '🔍 Extracting from: $imageData (type: ${imageData.runtimeType})',
    );

    if (imageData == null) return null;

    // الحالة 1: String مباشر
    if (imageData is String) {
      final trimmed = imageData.trim();
      if (trimmed.isEmpty) return null;

      // محاولة استخراج الرابط من النص إذا كان على شكل {id: x, url: ...}
      if (trimmed.startsWith('{') && trimmed.contains('url:')) {
        // استخدام Regex لاستخراج الرابط
        final regex = RegExp(r'url:\s*([^}\s]+)');
        final match = regex.firstMatch(trimmed);
        if (match != null) {
          final extractedUrl = match.group(1);
          if (extractedUrl != null && extractedUrl.isNotEmpty) {
            debugPrint('✅ Extracted URL from text: $extractedUrl');
            return extractedUrl;
          }
        }
      }

      // إذا كان الرابط مباشراً
      if (trimmed.startsWith('http')) {
        debugPrint('✅ Using direct URL: $trimmed');
        return trimmed;
      }

      return trimmed;
    }

    // الحالة 2: Map حقيقي
    if (imageData is Map) {
      if (imageData.containsKey('url')) {
        final url = imageData['url'];
        if (url is String && url.isNotEmpty) {
          debugPrint('✅ Extracted from map: $url');
          return url;
        }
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
      debugPrint('🌐 Using full URL: $cleanPath');
      return cleanPath;
    }

    // الحصول على baseUrl وإزالة الـ / من النهاية
    String baseUrl = ApiConstants.baseUrl;
    while (baseUrl.endsWith('/')) {
      baseUrl = baseUrl.substring(0, baseUrl.length - 1);
    }

    // إزالة الـ / من بداية المسار
    while (cleanPath.startsWith('/')) {
      cleanPath = cleanPath.substring(1);
    }

    final fullUrl = '$baseUrl/$cleanPath';
    debugPrint('🏗️ Built URL: $fullUrl');
    return fullUrl;
  }

  /// الحصول على رابط الصورة من المنتج
  String? _getProductImageUrl(ProductModel product) {
    debugPrint('\n📸 Product ${product.id} - Images: ${product.images}');

    if (product.images != null && product.images!.isNotEmpty) {
      final firstImage = product.images!.first;
      final extractedUrl = _extractImageUrl(firstImage);

      if (extractedUrl != null && extractedUrl.isNotEmpty) {
        return _buildFullImageUrl(extractedUrl);
      }
    }

    debugPrint('❌ No valid image for product ${product.id}\n');
    return null;
  }

  /// بناء واجهة الصورة
  Widget _buildProductImage(
    ProductModel product,
    double cardWidth,
    double cardHeight,
  ) {
    final imageUrl = _getProductImageUrl(product);

    if (imageUrl == null || imageUrl.isEmpty) {
      return _buildImagePlaceholder(cardWidth, cardHeight);
    }

    debugPrint('✅ FINAL URL: $imageUrl\n');

    return CachedNetworkImage(
      imageUrl: imageUrl,
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      memCacheWidth: 500,
      memCacheHeight: 500,
      placeholder: (context, url) => Container(
        color: Colors.grey[100],
        child: Center(
          child: SizedBox(
            width: cardWidth * 0.1,
            height: cardWidth * 0.1,
            child: const CircularProgressIndicator(
              color: Color(0xffFF580E),
              strokeWidth: 2,
            ),
          ),
        ),
      ),
      errorWidget: (context, url, error) {
        debugPrint('❌ Load failed: $url');
        return _buildImagePlaceholder(cardWidth, cardHeight);
      },
    );
  }

  /// Placeholder عند فشل التحميل
  Widget _buildImagePlaceholder(double cardWidth, double cardHeight) {
    return Container(
      color: Colors.grey[100],
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.image_not_supported_outlined,
            color: Colors.grey.shade400,
            size: cardWidth * 0.15,
          ),
          SizedBox(height: cardHeight * 0.04),
          Text(
            'No Image',
            style: TextStyle(
              fontSize: cardWidth * 0.05,
              color: Colors.grey.shade600,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    fetchCategoryProducts();
    context.read<FavoriteCubit>().loadFavorites();
    _searchController.addListener(_onSearchChanged);

    debugPrint('\n🔧 ========== INIT ==========');
    debugPrint('🔧 Base URL: ${ApiConstants.baseUrl}');
    debugPrint('🔧 =========================\n');
  }

  @override
  void dispose() {
    _searchController.removeListener(_onSearchChanged);
    _searchController.dispose();
    _scrollController.dispose();
    _searchDebounce?.cancel();
    _filterCubit.close();
    if (!_cancelToken.isCancelled) {
      _cancelToken.cancel("Disposed");
    }
    super.dispose();
  }

  void _onSearchChanged() {
    final query = _searchController.text.trim();
    if (query.isEmpty) return;

    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 500), () {
      if (!mounted) return;
      if (query.isNotEmpty) {
        fetchCategoryProducts(
          searchQuery: query,
          minPrice: _currentMinPrice,
          maxPrice: _currentMaxPrice,
        );
      }
    });
  }

  void _resetSearch() {
    _searchDebounce?.cancel();
    if (!mounted) return;
    _searchController.clear();
    setState(() => _isSearchLoading = false);
    fetchCategoryProducts(
      minPrice: _currentMinPrice,
      maxPrice: _currentMaxPrice,
    );
  }

  int _safeInt(double v) {
    if (v.isNaN || v.isInfinite) return 0;
    if (v < 0) return 0;
    return v.round();
  }

  Future<void> fetchCategoryProducts({
    String? searchQuery,
    double? minPrice,
    double? maxPrice,
  }) async {
    try {
      if (!mounted) return;

      setState(() {
        if (searchQuery != null && searchQuery.isNotEmpty) {
          _isSearchLoading = true;
          _isLoading = false;
        } else {
          _isLoading = true;
          _isSearchLoading = false;
        }
        _hasError = false;
      });

      final token = await _storage.read(key: 'user_token');
      final headers = {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      };
      if (token != null && token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }

      if (!_cancelToken.isCancelled) {
        _cancelToken.cancel('cancelling previous');
      }
      _cancelToken = CancelToken();

      final double effectiveMin = minPrice ?? _currentMinPrice;
      final double effectiveMax = maxPrice ?? _currentMaxPrice;

      final Map<String, dynamic> queryParams = {
        'name': widget.apiName,
        'min_price': _safeInt(effectiveMin),
        'max_price': _safeInt(effectiveMax),
        if (searchQuery != null && searchQuery.isNotEmpty)
          'search': searchQuery,
      };

      final String fullUrl = '${ApiConstants.baseUrl}/user/products-byCategory';

      final response = await _dio.get(
        fullUrl,
        queryParameters: queryParams,
        options: Options(headers: headers, validateStatus: (_) => true),
        cancelToken: _cancelToken,
      );

      if (!mounted) return;

      if (response.statusCode == 200) {
        try {
          dynamic raw = response.data;
          if (raw is String) raw = jsonDecode(raw);

          final responseMap = raw as Map<String, dynamic>;
          final dataMap = responseMap['data'] as Map<String, dynamic>;

          final List<dynamic> productsJson = (dataMap['data'] is List)
              ? dataMap['data'] as List<dynamic>
              : <dynamic>[];

          final products = productsJson
              .map((e) => ProductModel.fromJson(e as Map<String, dynamic>))
              .toList();

          setState(() {
            _filteredProducts = products;
            _isLoading = false;
            _isSearchLoading = false;
            _hasError = false;
            _isFilterActive =
                (searchQuery != null && searchQuery.isNotEmpty) ||
                (_currentMinPrice > 0) ||
                (_currentMaxPrice != kFilterMaxPrice);
            _currentMinPrice = effectiveMin;
            _currentMaxPrice = effectiveMax;
          });
        } catch (parseError) {
          debugPrint('Parsing error: $parseError');
          setState(() {
            _filteredProducts = [];
            _isLoading = false;
            _isSearchLoading = false;
            _hasError = true;
          });
        }
      } else {
        setState(() {
          _isLoading = false;
          _isSearchLoading = false;
          _hasError = true;
        });
      }
    } catch (e) {
      if (e is DioException && e.type == DioExceptionType.cancel) return;
      debugPrint('Request error: $e');
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _isSearchLoading = false;
        _hasError = true;
      });
    }
  }

  Future<void> _onRefresh() async {
    await fetchCategoryProducts(
      searchQuery: _searchController.text.isNotEmpty
          ? _searchController.text
          : null,
      minPrice: _currentMinPrice,
      maxPrice: _currentMaxPrice,
    );
  }

  void _showFilterBottomSheet(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final screenHeight = MediaQuery.of(context).size.height;
    showModalBottomSheet<Map<String, dynamic>?>(
      context: context,
      isScrollControlled: true,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(screenWidth * 0.05),
        ),
      ),
      builder: (_) => FilterProudctsBottomSheet(
        screenWidth: screenWidth,
        screenHeight: screenHeight,
        initialFilterState: FilterProductsState(
          minPrice: _currentMinPrice,
          maxPrice: _currentMaxPrice,
        ),
        onApplyFilters: (filters) => _handleFilterApply(filters),
      ),
    );
  }

  void _handleFilterApply(Map<String, dynamic> filters) {
    if (!mounted) return;
    setState(() {
      _currentMinPrice = (filters['minPrice'] as num?)?.toDouble() ?? 0;
      _currentMaxPrice =
          (filters['maxPrice'] as num?)?.toDouble() ?? kFilterMaxPrice;
    });
    fetchCategoryProducts(
      searchQuery: _searchController.text.isNotEmpty
          ? _searchController.text
          : null,
      minPrice: _currentMinPrice,
      maxPrice: _currentMaxPrice,
    );
  }

  void _resetFilters() {
    _searchController.clear();
    setState(() {
      _currentMinPrice = 0;
      _currentMaxPrice = kFilterMaxPrice;
    });
    fetchCategoryProducts(minPrice: 0, maxPrice: kFilterMaxPrice);
  }

  void _goToDetails(int id, Map<String, dynamic> data) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ProductDetails(productId: id, initialProductData: data),
      ),
    );
  }

  Widget _buildShimmer(double screenWidth) {
    return GridView.builder(
      controller: _scrollController,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 16,
        mainAxisSpacing: 16,
        childAspectRatio: 0.65,
      ),
      itemCount: 6,
      itemBuilder: (context, index) => Shimmer.fromColors(
        baseColor: Colors.grey[300]!,
        highlightColor: Colors.grey[100]!,
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
    );
  }

  Widget buildSearchFilterBar(double screenWidth) {
    return Padding(
      padding: EdgeInsetsDirectional.symmetric(horizontal: screenWidth * 0.04),
      child: Row(
        children: [
          Expanded(
            child: Container(
              height: screenWidth * 0.12,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xffE9E9E9)),
                boxShadow: [
                  BoxShadow(
                    color: const Color.fromRGBO(128, 128, 128, 0.2),
                    blurRadius: 5,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Padding(
                    padding: EdgeInsetsDirectional.only(
                      start: screenWidth * 0.035,
                    ),
                    child: Icon(
                      Icons.search,
                      color: Colors.grey,
                      size: screenWidth * 0.06,
                    ),
                  ),
                  Expanded(
                    child: Stack(
                      children: [
                        TextField(
                          controller: _searchController,
                          textDirection:
                              Directionality.of(context) == TextDirection.rtl
                              ? TextDirection.rtl
                              : TextDirection.ltr,
                          textAlign: TextAlign.start,
                          style: TextStyle(
                            fontSize: screenWidth * 0.03,
                            color: Colors.black87,
                          ),
                          decoration: InputDecoration(
                            hintText: S.of(context).search,
                            hintTextDirection:
                                Directionality.of(context) == TextDirection.rtl
                                ? TextDirection.rtl
                                : TextDirection.ltr,
                            hintStyle: TextStyle(
                              fontSize: screenWidth * 0.03,
                              color: Colors.grey.shade600,
                            ),
                            border: InputBorder.none,
                            contentPadding: EdgeInsetsDirectional.symmetric(
                              vertical: screenWidth * 0.035,
                              horizontal: screenWidth * 0.03,
                            ),
                          ),
                        ),
                        if (_isSearchLoading)
                          Positioned.fill(
                            child: Container(
                              color: Colors.white.withOpacity(0.8),
                              child: Center(
                                child: SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: KprimaryColor,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (_searchController.text.isNotEmpty && !_isSearchLoading)
                    IconButton(
                      icon: Icon(
                        Icons.clear,
                        size: screenWidth * 0.05,
                        color: Colors.grey,
                      ),
                      onPressed: () {
                        _searchController.clear();
                        _resetSearch();
                      },
                    ),
                ],
              ),
            ),
          ),
          SizedBox(width: screenWidth * 0.02),
          GestureDetector(
            onTap: () => _showFilterBottomSheet(context),
            child: Container(
              height: screenWidth * 0.12,
              width: screenWidth * 0.12,
              decoration: BoxDecoration(
                color: KprimaryColor,
                borderRadius: BorderRadius.circular(8),
                boxShadow: [
                  BoxShadow(
                    color: const Color.fromRGBO(128, 128, 128, 0.2),
                    blurRadius: 5,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Icon(
                Icons.tune,
                color: Colors.white,
                size: screenWidth * 0.05,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ==================== بناء بطاقة المنتج ====================
  Widget buildCard(
    ProductModel product,
    bool isFav,
    bool isAdded,
    double screenWidth,
  ) {
    final cardWidth = (screenWidth - 48) / 2;
    final cardHeight = cardWidth * 1.4;
    final productMap = product.toMap();

    final originalPrice = _getProductOriginalPrice(product);
    final priceAfterDiscount = _getProductPriceAfterDiscount(product);
    final currency = _getProductCurrency(product);
    final hasValidDiscount = _hasValidDiscount(product);
    final isOutOfStock = product.status == "out of stock";

    final formattedPriceAfterDiscount = _formatPrice(priceAfterDiscount);
    final formattedOriginalPrice = _formatPrice(originalPrice);

    return GestureDetector(
      onTap: () => _goToDetails(product.id, productMap),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(cardWidth * 0.05),
          boxShadow: [
            BoxShadow(
              color: Colors.grey.withAlpha(51),
              blurRadius: 5,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              flex: 4,
              child: ClipRRect(
                borderRadius: BorderRadius.vertical(
                  top: Radius.circular(cardWidth * 0.05),
                ),
                child: Stack(
                  children: [
                    _buildProductImage(product, cardWidth, cardHeight),
                    Positioned(
                      top: cardWidth * 0.05,
                      left: cardWidth * 0.05,
                      child: GestureDetector(
                        onTap: () => context
                            .read<FavoriteCubit>()
                            .toggleFavoriteWithApi(product.id),
                        child: Container(
                          padding: EdgeInsets.all(cardWidth * 0.03),
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.black54,
                          ),
                          child: Icon(
                            isFav ? Icons.favorite : Icons.favorite_border,
                            color: isFav
                                ? const Color(0xffFF580E)
                                : Colors.white,
                            size: cardWidth * 0.1,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              flex: 3,
              child: Padding(
                padding: EdgeInsets.all(cardWidth * 0.04),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      product.name,
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        fontSize: cardHeight * 0.05,
                        fontWeight: FontWeight.bold,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    SizedBox(height: cardHeight * 0.01),
                    Text(
                      product.description,
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        fontSize: cardHeight * 0.045,
                        color: Colors.grey[700],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    SizedBox(height: cardHeight * 0.01),
                    hasValidDiscount
                        ? Row(
                            children: [
                              Text(
                                "$formattedPriceAfterDiscount $currency",
                                style: TextStyle(
                                  fontSize: cardHeight * 0.05,
                                  fontWeight: FontWeight.bold,
                                  color: const Color(0xffFF580E),
                                ),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                formattedOriginalPrice,
                                style: TextStyle(
                                  fontSize: cardHeight * 0.04,
                                  color: Colors.grey[600],
                                  decoration: TextDecoration.lineThrough,
                                ),
                              ),
                            ],
                          )
                        : Text(
                            "$formattedPriceAfterDiscount $currency",
                            style: TextStyle(
                              fontSize: cardHeight * 0.05,
                              fontWeight: FontWeight.bold,
                              color: const Color(0xffFF580E),
                            ),
                          ),
                    const Spacer(),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: isOutOfStock
                            ? null
                            : () => context.read<CartCubit>().toggleCartWithApi(
                                product.id,
                                productMap,
                              ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: isOutOfStock || isAdded
                              ? const Color.fromRGBO(128, 128, 128, 0.3)
                              : const Color(0xffFF580E),
                          minimumSize: Size(double.infinity, cardHeight * 0.14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(
                              cardWidth * 0.15,
                            ),
                          ),
                        ),
                        child: Text(
                          isOutOfStock
                              ? S.of(context).NotAvailable
                              : isAdded
                              ? S.of(context).addedToCart
                              : S.of(context).AddtoCart,
                          style: TextStyle(
                            fontSize: cardHeight * 0.045,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                    const Spacer(),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget buildEmptyState() {
    final screenWidth = MediaQuery.of(context).size.width;
    final screenHeight = MediaQuery.of(context).size.height;
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Image.asset(
            "Assets/magnifying-glass.png",
            width: screenWidth * 0.5,
            height: screenWidth * 0.5,
          ),
          SizedBox(height: screenHeight * 0.04),
          Text(
            _searchController.text.isNotEmpty || _isFilterActive
                ? S.of(context).noResultsToShow
                : S.of(context).noAdsYet,
            style: TextStyle(fontSize: screenWidth * 0.035, color: Colors.grey),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final screenHeight = MediaQuery.of(context).size.height;
    final textDirection = Directionality.of(context);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.white,
        statusBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        appBar: CustomAppBar(title: widget.displayName),
        backgroundColor: Colors.grey[100],
        body: Directionality(
          textDirection: textDirection,
          child: Column(
            children: [
              SizedBox(height: screenHeight * 0.02),
              buildSearchFilterBar(screenWidth),
              SizedBox(height: screenHeight * 0.02),
              if (_isFilterActive || _searchController.text.isNotEmpty)
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: screenWidth * 0.04),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${S.of(context).filteredResults}: ${_filteredProducts.length}',
                        style: TextStyle(
                          fontSize: screenWidth * 0.035,
                          fontWeight: FontWeight.bold,
                          color: KprimaryColor,
                        ),
                      ),
                      if ((_isFilterActive ||
                              _searchController.text.isNotEmpty) &&
                          _filteredProducts.isNotEmpty)
                        TextButton(
                          onPressed: _resetFilters,
                          child: Text(
                            S.of(context).clearAll,
                            style: TextStyle(
                              fontSize: screenWidth * 0.035,
                              color: Colors.red,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: screenWidth * 0.04),
                  child: RefreshIndicator(
                    color: KprimaryColor,
                    onRefresh: _onRefresh,
                    child: _isLoading
                        ? _buildShimmer(screenWidth)
                        : _hasError
                        ? Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.network_check,
                                  color: Colors.grey,
                                  size: screenWidth * 0.15,
                                ),
                                SizedBox(height: screenHeight * 0.02),
                                Text(
                                  S.of(context).connectionTimeout,
                                  style: TextStyle(
                                    fontSize: screenWidth * 0.035,
                                    color: Colors.grey[700],
                                  ),
                                ),
                                SizedBox(height: screenHeight * 0.02),
                                ElevatedButton(
                                  onPressed: () => fetchCategoryProducts(
                                    searchQuery:
                                        _searchController.text.isNotEmpty
                                        ? _searchController.text
                                        : null,
                                    minPrice: _currentMinPrice,
                                    maxPrice: _currentMaxPrice,
                                  ),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: KprimaryColor,
                                  ),
                                  child: Text(
                                    S.of(context).tryAgain,
                                    style: TextStyle(color: Colors.white),
                                  ),
                                ),
                              ],
                            ),
                          )
                        : _filteredProducts.isEmpty
                        ? buildEmptyState()
                        : BlocBuilder<FavoriteCubit, Set<int>>(
                            builder: (context, favoriteIds) {
                              return BlocBuilder<CartCubit, CartState>(
                                builder: (context, cartState) {
                                  return GridView.builder(
                                    controller: _scrollController,
                                    gridDelegate:
                                        const SliverGridDelegateWithFixedCrossAxisCount(
                                          crossAxisCount: 2,
                                          crossAxisSpacing: 16,
                                          mainAxisSpacing: 16,
                                          childAspectRatio: 0.65,
                                        ),
                                    itemCount: _filteredProducts.length,
                                    itemBuilder: (context, index) {
                                      final product = _filteredProducts[index];
                                      return buildCard(
                                        product,
                                        favoriteIds.contains(product.id),
                                        cartState.cartIds.contains(product.id),
                                        screenWidth,
                                      );
                                    },
                                  );
                                },
                              );
                            },
                          ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
