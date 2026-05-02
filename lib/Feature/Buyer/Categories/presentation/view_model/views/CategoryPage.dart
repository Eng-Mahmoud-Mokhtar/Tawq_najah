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
import '../../../../Home/presentation/view_model/views/widgets/ImageHome.dart';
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
    // تنسيق السعر لإزالة الأصفار غير الضرورية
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
    // استخدام السعر بعد الخصم من الموديل إذا كان موجوداً
    final priceAfterDiscount = _getSafePrice(product.priceAfterDiscount);
    if (priceAfterDiscount > 0) {
      return priceAfterDiscount;
    }
    // حساب السعر بعد الخصم إذا لم يكن موجوداً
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

  // دالة للحصول على العملة (من المنتج أو SYP كقيمة افتراضية)
  String _getProductCurrency(ProductModel product) {
    final currency = _getSafeString(product.currencyType);
    return currency.isNotEmpty ? currency : S.of(context).SYP;
  }
  // ==================== نهاية دوال معالجة الأسعار ====================

  // دالة لطباعة الـ Request
  void _logRequest(String method, String url, Map<String, dynamic>? queryParams, Map<String, String>? headers, dynamic body) {
    print('\n╔══════════════════════════════════════════════════════════════╗');
    print('║                      🌐 API REQUEST                           ║');
    print('╠══════════════════════════════════════════════════════════════╣');
    print('║ 📍 ENDPOINT: $method $url');

    if (headers != null && headers.isNotEmpty) {
      print('╠══════════════════════════════════════════════════════════════╣');
      print('║ 📋 HEADERS:');
      headers.forEach((key, value) {
        if (key.toLowerCase() == 'authorization') {
          String maskedToken = value.length > 30
              ? '${value.substring(0, 20)}...${value.substring(value.length - 10)}'
              : '***HIDDEN***';
          print('║    $key: Bearer $maskedToken');
        } else {
          print('║    $key: $value');
        }
      });
    }

    if (queryParams != null && queryParams.isNotEmpty) {
      print('╠══════════════════════════════════════════════════════════════╣');
      print('║ 🔍 QUERY PARAMETERS:');
      queryParams.forEach((key, value) {
        print('║    $key: $value');
      });
    }

    if (body != null) {
      print('╠══════════════════════════════════════════════════════════════╣');
      print('║ 📦 REQUEST BODY:');
      print('║    ${_prettyPrintJson(body)}');
    }

    print('╚══════════════════════════════════════════════════════════════╝\n');
  }

  // دالة لطباعة الـ Response
  void _logResponse(String method, String url, int? statusCode, dynamic data) {
    print('\n╔══════════════════════════════════════════════════════════════╗');
    print('║                      ✅ API RESPONSE                          ║');
    print('╠══════════════════════════════════════════════════════════════╣');
    print('║ 📍 ENDPOINT: $method $url');
    print('║ 📊 STATUS CODE: $statusCode');

    if (statusCode != null) {
      if (statusCode >= 200 && statusCode < 300) {
        print('║ 🟢 STATUS: SUCCESS');
      } else if (statusCode >= 400 && statusCode < 500) {
        print('║ 🟡 STATUS: CLIENT ERROR');
      } else if (statusCode >= 500) {
        print('║ 🔴 STATUS: SERVER ERROR');
      }
    }

    print('╠══════════════════════════════════════════════════════════════╣');
    print('║ 📦 RESPONSE BODY:');
    print('║    ${_prettyPrintJson(data)}');
    print('╚══════════════════════════════════════════════════════════════╝\n');
  }

  // دالة لطباعة الـ Error
  void _logError(String method, String url, dynamic error, dynamic response) {
    print('\n╔══════════════════════════════════════════════════════════════╗');
    print('║                      ❌ API ERROR                            ║');
    print('╠══════════════════════════════════════════════════════════════╣');
    print('║ 📍 ENDPOINT: $method $url');
    print('║ 💬 ERROR: $error');
    if (response != null) {
      print('╠══════════════════════════════════════════════════════════════╣');
      print('║ 📦 ERROR RESPONSE:');
      print('║    ${_prettyPrintJson(response)}');
    }
    print('╚══════════════════════════════════════════════════════════════╝\n');
  }

  String _prettyPrintJson(dynamic data) {
    try {
      if (data is Map || data is List) {
        String jsonString = const JsonEncoder.withIndent('  ').convert(data);
        // لو الـ JSON طويل جداً، نختصره
        if (jsonString.length > 1000) {
          jsonString = jsonString.substring(0, 1000) + '... (truncated)';
        }
        return jsonString;
      } else {
        return data.toString();
      }
    } catch (e) {
      return data.toString();
    }
  }

  @override
  void initState() {
    super.initState();
    fetchCategoryProducts();
    context.read<FavoriteCubit>().loadFavorites();
    _searchController.addListener(_onSearchChanged);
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
    if (query.isEmpty) {
      return;
    }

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
    setState(() {
      _isSearchLoading = false;
    });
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

      if (searchQuery != null && searchQuery.isNotEmpty) {
        setState(() {
          _isSearchLoading = true;
          _isLoading = false;
          _hasError = false;
          _errorMessage = '';
        });
      } else {
        setState(() {
          _isLoading = true;
          _isSearchLoading = false;
          _hasError = false;
          _errorMessage = '';
        });
      }

      final token = await _storage.read(key: 'user_token');
      final headers = {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      };
      if (token != null) headers['Authorization'] = 'Bearer $token';

      try {
        if (!_cancelToken.isCancelled) {
          _cancelToken.cancel('cancelling previous');
        }
      } catch (_) {}
      _cancelToken = CancelToken();

      final double effectiveMin = minPrice ?? _currentMinPrice;
      final double effectiveMax = maxPrice ?? _currentMaxPrice;

      final Map<String, dynamic> queryParams = {'name': widget.apiName};

      if (searchQuery != null && searchQuery.isNotEmpty) {
        queryParams['search'] = searchQuery;
      }

      queryParams['min_price'] = _safeInt(effectiveMin);
      queryParams['max_price'] = _safeInt(effectiveMax);

      // 🟢 طباعة الـ REQUEST قبل ما نبعته
      final String fullUrl = '${ApiConstants.baseUrl}/user/products-byCategory';
      _logRequest('GET', fullUrl, queryParams, headers, null);

      final response = await _dio.get(
        fullUrl,
        queryParameters: queryParams,
        options: Options(headers: headers, validateStatus: (_) => true),
        cancelToken: _cancelToken,
      );

      // 🟢 طباعة الـ RESPONSE
      _logResponse('GET', fullUrl, response.statusCode, response.data);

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

          if (!mounted) return;

          setState(() {
            _filteredProducts = products;
            _isLoading = false;
            _isSearchLoading = false;
            _hasError = false;

            _isFilterActive = (searchQuery != null && searchQuery.isNotEmpty) ||
                (_currentMinPrice > 0) ||
                (_currentMaxPrice != kFilterMaxPrice);
            _currentMinPrice = effectiveMin;
            _currentMaxPrice = effectiveMax;

            _filterCubit.updateFilters(
              minPrice: _currentMinPrice,
              maxPrice: _currentMaxPrice,
            );
          });
        } catch (parseError) {
          debugPrint('Parsing error: $parseError');
          if (!mounted) return;
          setState(() {
            _filteredProducts = [];
            _isLoading = false;
            _isSearchLoading = false;
            _hasError = true;
            _errorMessage = '';
          });
        }
      } else {
        debugPrint('Server error: ${response.statusCode} | ${response.data}');
        if (!mounted) return;
        setState(() {
          _isLoading = false;
          _isSearchLoading = false;
          _hasError = true;
          _errorMessage = '';
        });
      }
    } catch (e) {
      // 🔴 طباعة الـ ERROR
      _logError('GET', '${ApiConstants.baseUrl}/user/products-byCategory', e, null);

      if (e is DioException && e.type == DioExceptionType.cancel) return;
      debugPrint('Request error: $e');
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _isSearchLoading = false;
        _hasError = true;
        _errorMessage = '';
      });
    }
  }

  Future<void> _onRefresh() async {
    await fetchCategoryProducts(
      searchQuery: _searchController.text.isNotEmpty ? _searchController.text : null,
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
        onApplyFilters: (filters) {
          _handleFilterApply(filters);
        },
      ),
    );
  }

  void _handleFilterApply(Map<String, dynamic> filters) {
    if (!mounted) return;

    setState(() {
      _currentMinPrice = (filters['minPrice'] as num?)?.toDouble() ?? 0;
      _currentMaxPrice = (filters['maxPrice'] as num?)?.toDouble() ?? kFilterMaxPrice;
    });

    final searchQuery = _searchController.text.isNotEmpty ? _searchController.text : null;

    fetchCategoryProducts(
      searchQuery: searchQuery,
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
    final cardWidth = (screenWidth - 48) / 2;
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
            borderRadius: BorderRadius.circular(cardWidth * 0.05),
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
                            fontWeight: FontWeight.bold,
                          ),
                          decoration: InputDecoration(
                            hintText: S.of(context).search,
                            hintTextDirection:
                            Directionality.of(context) == TextDirection.rtl
                                ? TextDirection.rtl
                                : TextDirection.ltr,
                            hintStyle: TextStyle(
                              fontSize: screenWidth * 0.03,
                              fontWeight: FontWeight.bold,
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

  // ==================== بناء بطاقة المنتج المحسنة ====================
  Widget buildCard(
      ProductModel product,
      bool isFav,
      bool isAdded,
      double screenWidth,
      ) {
    final cardWidth = (screenWidth - 48) / 2;
    final cardHeight = cardWidth * 1.4;
    final productMap = product.toMap()
      ..['images'] = ImageHome.processImageList(product.images);

    // استخدام الدوال الآمنة لعرض الأسعار
    final originalPrice = _getProductOriginalPrice(product);
    final discount = _getProductDiscount(product);
    final priceAfterDiscount = _getProductPriceAfterDiscount(product);
    final currency = _getProductCurrency(product); // استخدام الدالة الموحدة
    final hasValidDiscount = _hasValidDiscount(product);
    final isOutOfStock = product.status == "out of stock";

    // تنسيق الأسعار
    final formattedPriceAfterDiscount = _formatPrice(priceAfterDiscount);
    final formattedOriginalPrice = _formatPrice(originalPrice);
    final formattedDiscount = _formatPrice(discount);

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
                borderRadius: BorderRadius.vertical(top: Radius.circular(cardWidth * 0.05)),
                child: Stack(
                  children: [
                    CachedNetworkImage(
                      imageUrl: product.images.isNotEmpty
                          ? ImageHome.getValidImageUrl(product.images.first)
                          : '',
                      fit: BoxFit.cover,
                      width: double.infinity,
                      height: double.infinity,
                      placeholder: (context, url) => Container(
                        color: Colors.grey[100],
                        child: const Center(
                          child: CircularProgressIndicator(
                            color: Color(0xffFF580E),
                            strokeWidth: 2,
                          ),
                        ),
                      ),
                      errorWidget: (context, url, error) => Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.image_not_supported_outlined,
                            color: Colors.grey.shade400,
                            size: cardWidth * 0.15,
                          ),
                          SizedBox(height: cardHeight * 0.04),
                          Text(
                            S.of(context).errorLoadingCategories,
                            style: TextStyle(
                              fontSize: cardWidth * 0.05,
                              color: Colors.grey.shade600,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Positioned(
                      top: cardWidth * 0.05,
                      left: cardWidth * 0.05,
                      child: GestureDetector(
                        onTap: () => context.read<FavoriteCubit>().toggleFavoriteWithApi(product.id),
                        child: Container(
                          padding: EdgeInsets.all(cardWidth * 0.03),
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.black54,
                          ),
                          child: Icon(
                            isFav ? Icons.favorite : Icons.favorite_border,
                            color: isFav ? const Color(0xffFF580E) : Colors.white,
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
                    Align(
                      alignment: Alignment.centerRight,
                      child: Text(
                        product.name,
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          fontSize: cardHeight * 0.05,
                          fontWeight: FontWeight.bold,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    SizedBox(height: cardHeight * 0.01),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Text(
                        product.description,
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          fontSize: cardHeight * 0.045,
                          color: Colors.grey[700],
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    SizedBox(height: cardHeight * 0.01),
                    // عرض السعر في سطر واحد - العملة مرة واحدة فقط
                    Container(
                      constraints: BoxConstraints(maxWidth: cardWidth * 0.9),
                      child: hasValidDiscount
                          ? Row(
                        mainAxisAlignment: MainAxisAlignment.start,
                        children: [
                          Flexible(
                            child: Text(
                              "$formattedPriceAfterDiscount ${S.of(context).SYP}",
                              style: TextStyle(
                                fontSize: cardHeight * 0.05,
                                fontWeight: FontWeight.bold,
                                color: const Color(0xffFF580E),
                              ),
                              overflow: TextOverflow.ellipsis,
                              softWrap: false,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              formattedOriginalPrice,
                              style: TextStyle(
                                fontSize: cardHeight * 0.04,
                                color: Colors.grey[600],
                                decoration: TextDecoration.lineThrough,
                              ),
                              overflow: TextOverflow.ellipsis,
                              softWrap: false,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              "$formattedDiscount%",
                              style: TextStyle(
                                fontSize: cardHeight * 0.04,
                                color: KprimaryColor,
                                fontWeight: FontWeight.bold,
                              ),
                              overflow: TextOverflow.ellipsis,
                              softWrap: false,
                            ),
                          ),
                        ],
                      )
                          : Text(
                        "$formattedPriceAfterDiscount ${S.of(context).SYP}",
                        style: TextStyle(
                          fontSize: cardHeight * 0.05,
                          fontWeight: FontWeight.bold,
                          color: const Color(0xffFF580E),
                        ),
                        overflow: TextOverflow.ellipsis,
                        maxLines: 1,
                      ),
                    ),
                    const Spacer(),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: isOutOfStock
                            ? null
                            : () => context.read<CartCubit>().toggleCartWithApi(product.id, productMap),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: isOutOfStock
                              ? const Color.fromRGBO(128, 128, 128, 0.3)
                              : isAdded
                              ? const Color.fromRGBO(128, 128, 128, 0.3)
                              : const Color(0xffFF580E),
                          minimumSize: Size(double.infinity, cardHeight * 0.14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(cardWidth * 0.15),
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
                          overflow: TextOverflow.ellipsis,
                          maxLines: 1,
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
  // ==================== نهاية بناء بطاقة المنتج ====================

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
            fit: BoxFit.contain,
          ),
          SizedBox(height: screenHeight * 0.04),
          Text(
            _searchController.text.isNotEmpty || _isFilterActive
                ? S.of(context).noResultsToShow
                : S.of(context).noAdsYet,
            style: TextStyle(
              fontSize: screenWidth * 0.035,
              color: Colors.grey,
              fontWeight: FontWeight.w600,
            ),
          ),
          SizedBox(height: screenHeight * 0.1),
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
              SizedBox(height: screenHeight * 0.01),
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
                          Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: screenWidth * 0.03,
                            ),
                            child: Text(
                              S.of(context).connectionTimeout,
                              style: TextStyle(
                                fontSize: screenWidth * 0.035,
                                color: Colors.grey[700],
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ),
                          SizedBox(height: screenHeight * 0.02),
                          ElevatedButton(
                            onPressed: () => fetchCategoryProducts(
                              searchQuery: _searchController.text.isNotEmpty
                                  ? _searchController.text
                                  : null,
                              minPrice: _currentMinPrice,
                              maxPrice: _currentMaxPrice,
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: KprimaryColor,
                              shape: RoundedRectangleBorder(
                                borderRadius:
                                BorderRadius.circular(8),
                              ),
                            ),
                            child: Text(
                              S.of(context).tryAgain,
                              style: TextStyle(
                                fontSize: screenWidth * 0.035,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          SizedBox(height: screenHeight * 0.1),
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
                                final product =
                                _filteredProducts[index];
                                final isFav =
                                favoriteIds.contains(product.id);
                                final isAdded =
                                cartState.cartIds.contains(product.id);
                                return buildCard(
                                  product,
                                  isFav,
                                  isAdded,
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