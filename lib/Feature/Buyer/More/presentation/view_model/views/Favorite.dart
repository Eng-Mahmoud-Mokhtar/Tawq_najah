import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:shimmer/shimmer.dart';
import 'package:tawqalnajah/Feature/Buyer/Product/presentation/view_model/favorite_cubit.dart';
import 'package:tawqalnajah/Feature/Buyer/Product/presentation/view_model/views/ProductDetailsPage.dart';
import '../../../../../../Core/Services/api_constants.dart';
import '../../../../../../Core/Widgets/AppBar.dart';
import '../../../../../../Core/Widgets/buildImageError.dart';
import '../../../../../../Core/utiles/Colors.dart';
import '../../../../../../generated/l10n.dart';
import '../../../../Home/presentation/view_model/views/HomeStructure.dart';
import '../../../../Product/Data/Models/ProductModel.dart';
import '../../../../Product/presentation/view_model/cart_cubit.dart';
import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:connectivity_plus/connectivity_plus.dart';

class FavoritesPageState {
  final List<ProductModel> products;
  final bool isLoading;
  final Map<int, bool> favoriteLoading;
  final Map<int, bool> cartLoading;
  final String? errorMessage;
  final Set<int> serverFavoriteIds;

  FavoritesPageState({
    required this.products,
    required this.isLoading,
    Map<int, bool>? favoriteLoading,
    Map<int, bool>? cartLoading,
    this.errorMessage,
    Set<int>? serverFavoriteIds,
  })  : favoriteLoading = favoriteLoading ?? {},
        cartLoading = cartLoading ?? {},
        serverFavoriteIds = serverFavoriteIds ?? {};

  FavoritesPageState copyWith({
    List<ProductModel>? products,
    bool? isLoading,
    Map<int, bool>? favoriteLoading,
    Map<int, bool>? cartLoading,
    String? errorMessage,
    Set<int>? serverFavoriteIds,
  }) {
    return FavoritesPageState(
      products: products ?? this.products,
      isLoading: isLoading ?? this.isLoading,
      favoriteLoading: favoriteLoading ?? Map<int, bool>.from(this.favoriteLoading),
      cartLoading: cartLoading ?? Map<int, bool>.from(this.cartLoading),
      errorMessage: errorMessage,
      serverFavoriteIds: serverFavoriteIds ?? this.serverFavoriteIds,
    );
  }
}

class FavoritesPageCubit extends Cubit<FavoritesPageState> {
  final FavoriteCubit favoriteCubit;
  final CartCubit cartCubit;
  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  final Dio _dio = Dio();

  FavoritesPageCubit({
    required this.favoriteCubit,
    required this.cartCubit,
  }) : super(FavoritesPageState(products: [], isLoading: true, errorMessage: null, serverFavoriteIds: {}));

  Future<void> loadFavorites() async {
    emit(state.copyWith(isLoading: true, errorMessage: null));
    final connectivityResult = await Connectivity().checkConnectivity();
    if (connectivityResult == ConnectivityResult.none) {
      emit(state.copyWith(isLoading: true));
      return;
    }

    try {
      final token = await _storage.read(key: 'user_token');
      if (token == null) {
        emit(state.copyWith(products: [], isLoading: true));
        return;
      }

      _dio.options.headers = {
        'Accept': 'application/json',
        'Authorization': 'Bearer $token',
      };

      final response = await _dio.get(
        '${ApiConstants.baseUrl}/user/products-favorite',
        options: Options(validateStatus: (status) => status != null && status < 500),
      );

      dynamic json = response.data;
      if (json is String) json = jsonDecode(json);

      if (response.statusCode == 401) {
        emit(state.copyWith(products: [], isLoading: true));
        return;
      }

      final List<dynamic> list = (json['data'] != null && json['data']['data'] is List)
          ? json['data']['data']
          : [];

      final List<ProductModel> loaded = [];
      final Set<int> serverIds = {};

      for (var item in list) {
        if (item is Map<String, dynamic>) {
          try {
            final product = ProductModel.fromJson(item);
            loaded.add(product);
            serverIds.add(product.id);
          } catch (e) {}
        }
      }

      favoriteCubit.syncWithServerFavorites(serverIds);

      emit(state.copyWith(
        products: loaded,
        isLoading: false,
        errorMessage: null,
        serverFavoriteIds: serverIds,
      ));
    } catch (e) {
      emit(state.copyWith(isLoading: true));
    }
  }

  Future<void> toggleFavorite(int productId) async {
    final favLoading = Map<int, bool>.from(state.favoriteLoading);
    if (favLoading[productId] == true) return;

    favLoading[productId] = true;
    emit(state.copyWith(favoriteLoading: favLoading));

    try {
      await favoriteCubit.toggleFavoriteWithApi(productId);
      final updatedProducts = List<ProductModel>.from(state.products)
        ..removeWhere((p) => p.id == productId);
      final updatedServerIds = Set<int>.from(state.serverFavoriteIds)..remove(productId);
      emit(state.copyWith(
        products: updatedProducts,
        serverFavoriteIds: updatedServerIds,
      ));
    } catch (e) {} finally {
      favLoading[productId] = false;
      emit(state.copyWith(favoriteLoading: favLoading));
    }
  }

  Future<void> toggleCart(int productId, Map<String, dynamic> productData) async {
    final cartLoading = Map<int, bool>.from(state.cartLoading);
    if (cartLoading[productId] == true) return;

    cartLoading[productId] = true;
    emit(state.copyWith(cartLoading: cartLoading));

    try {
      await cartCubit.toggleCartWithApi(productId, productData);
    } catch (e) {} finally {
      cartLoading[productId] = false;
      emit(state.copyWith(cartLoading: cartLoading));
    }
  }
}

class FavoritesPage extends StatelessWidget {
  const FavoritesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final favCubit = context.read<FavoriteCubit>();
    final cartCubit = context.read<CartCubit>();

    return BlocProvider(
      create: (_) {
        final c = FavoritesPageCubit(favoriteCubit: favCubit, cartCubit: cartCubit);
        c.loadFavorites();
        Future.microtask(() {
          favCubit.loadFavorites();
        });
        return c;
      },
      child: const _FavoritesView(),
    );
  }
}

class _FavoritesView extends StatelessWidget {
  const _FavoritesView();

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

  String _getProductCurrency(ProductModel product, BuildContext context) {
    final currency = _getSafeString(product.currencyType);
    return currency.isNotEmpty ? currency : S.of(context).SYP;
  }
  // ==================== نهاية دوال معالجة الأسعار ====================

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
  String? _getProductImageUrl(ProductModel product) {
    if (product.images != null && product.images!.isNotEmpty) {
      final firstImage = product.images!.first;
      final extractedUrl = _extractImageUrl(firstImage);
      if (extractedUrl != null && extractedUrl.isNotEmpty) {
        return _buildFullImageUrl(extractedUrl);
      }
    }
    return null;
  }
  // ==================== نهاية دوال معالجة الصور ====================

  void _goToDetails(int id, Map<String, dynamic> data, BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ProductDetails(productId: id, initialProductData: data)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.of(context).size.width;
    final h = MediaQuery.of(context).size.height;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xfffafafa),
        appBar: CustomAppBar(title: S.of(context).favoriteProducts),
        body: BlocBuilder<FavoritesPageCubit, FavoritesPageState>(
          builder: (context, state) {
            if (state.isLoading) return _buildShimmer(w);
            if (state.products.isEmpty) return _buildEmptyState(context, w, h);

            return GridView.builder(
              padding: EdgeInsets.all(w * 0.04),
              itemCount: state.products.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: w * 0.04,
                crossAxisSpacing: w * 0.04,
                childAspectRatio: 0.65,
              ),
              itemBuilder: (_, index) {
                final p = state.products[index];
                final map = p.toMap();
                // لا نضيف 'images' هنا لأننا سنستخدم الدوال الجديدة

                return _buildCard(context, p, map, w);
              },
            );
          },
        ),
      ),
    );
  }

  Widget _buildCard(BuildContext context, ProductModel product, Map<String, dynamic> map, double w) {
    final cw = (w - 48) / 2;
    final ch = cw * 1.4;

    // استخدام الدوال الآمنة لعرض الأسعار
    final originalPrice = _getProductOriginalPrice(product);
    final discount = _getProductDiscount(product);
    final priceAfterDiscount = _getProductPriceAfterDiscount(product);
    final currency = _getProductCurrency(product, context);
    final hasValidDiscount = _hasValidDiscount(product);
    final isOutOfStock = product.status == "out of stock";

    // تنسيق الأسعار
    final formattedPriceAfterDiscount = _formatPrice(priceAfterDiscount);
    final formattedOriginalPrice = _formatPrice(originalPrice);
    final formattedDiscount = _formatPrice(discount);

    // الحصول على رابط الصورة المعالج
    final imageUrl = _getProductImageUrl(product);

    return GestureDetector(
      onTap: () => _goToDetails(product.id, map, context),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(cw * 0.05),
          boxShadow: [
            BoxShadow(
              color: Colors.grey.withOpacity(0.2),
              blurRadius: 5,
              offset: const Offset(0, 3),
            )
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              flex: 4,
              child: ClipRRect(
                borderRadius: BorderRadius.vertical(top: Radius.circular(cw * 0.05)),
                child: Stack(
                  children: [
                    // استخدام CachedNetworkImage مع الرابط المعالج
                    (imageUrl != null && imageUrl.isNotEmpty)
                        ? CachedNetworkImage(
                      imageUrl: imageUrl,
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
                      errorWidget: (_, __, ___) => buildImageErrorPlaceholder(context, cw, ch * 0.4),
                    )
                        : buildImageErrorPlaceholder(context, cw, ch * 0.4),
                    Positioned(
                      top: cw * 0.05,
                      left: cw * 0.05,
                      child: BlocSelector<FavoritesPageCubit, FavoritesPageState, bool>(
                        selector: (state) => state.favoriteLoading[product.id] ?? false,
                        builder: (context, isFavoriteLoading) {
                          final isFav = context.select<FavoritesPageCubit, bool>(
                                (c) => c.state.serverFavoriteIds.contains(product.id),
                          );
                          return GestureDetector(
                            onTap: () => context.read<FavoritesPageCubit>().toggleFavorite(product.id),
                            child: Container(
                              padding: EdgeInsets.all(cw * 0.03),
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.black54,
                              ),
                              child: isFavoriteLoading
                                  ? SizedBox(
                                width: cw * 0.06,
                                height: cw * 0.06,
                                child: const CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                              )
                                  : Icon(
                                isFav ? Icons.favorite : Icons.favorite_border,
                                color: isFav ? const Color(0xffFF580E) : Colors.white,
                                size: cw * 0.1,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              flex: 3,
              child: Padding(
                padding: EdgeInsets.all(cw * 0.04),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Align(
                      alignment: Alignment.centerRight,
                      child: Text(
                        product.name,
                        style: TextStyle(fontSize: ch * 0.05, fontWeight: FontWeight.bold),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    SizedBox(height: ch * 0.01),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Text(
                        product.description,
                        style: TextStyle(fontSize: ch * 0.045, color: Colors.grey[700]),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    SizedBox(height: ch * 0.01),
                    // عرض السعر في سطر واحد - العملة مرة واحدة فقط
                    Container(
                      constraints: BoxConstraints(maxWidth: cw * 0.9),
                      child: hasValidDiscount
                          ? Row(
                        mainAxisAlignment: MainAxisAlignment.start,
                        children: [
                          Flexible(
                            child: Text(
                              "$formattedPriceAfterDiscount $currency",
                              style: TextStyle(
                                fontSize: ch * 0.05,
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
                                fontSize: ch * 0.04,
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
                                fontSize: ch * 0.04,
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
                        "$formattedPriceAfterDiscount $currency",
                        style: TextStyle(
                          fontSize: ch * 0.05,
                          fontWeight: FontWeight.bold,
                          color: const Color(0xffFF580E),
                        ),
                        overflow: TextOverflow.ellipsis,
                        maxLines: 1,
                      ),
                    ),
                    const Spacer(),
                    BlocSelector<FavoritesPageCubit, FavoritesPageState, bool>(
                      selector: (state) => state.cartLoading[product.id] ?? false,
                      builder: (context, isCartLoading) {
                        final isAdded = context.select<CartCubit, bool>((c) => c.state.cartIds.contains(product.id));

                        return SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: isOutOfStock || isCartLoading
                                ? null
                                : () => context.read<FavoritesPageCubit>().toggleCart(product.id, map),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: isOutOfStock
                                  ? const Color.fromRGBO(128, 128, 128, 0.3)
                                  : isCartLoading
                                  ? Colors.grey.withOpacity(0.3)
                                  : isAdded
                                  ? Colors.grey.withOpacity(0.3)
                                  : const Color(0xffFF580E),
                              minimumSize: Size(double.infinity, ch * 0.14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(cw * 0.15),
                              ),
                            ),
                            child: isCartLoading
                                ? SizedBox(
                              width: ch * 0.03,
                              height: ch * 0.03,
                              child: const CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                            )
                                : Text(
                              isOutOfStock
                                  ? S.of(context).NotAvailable
                                  : isAdded
                                  ? S.of(context).addedToCart
                                  : S.of(context).AddtoCart,
                              style: TextStyle(fontSize: ch * 0.045, fontWeight: FontWeight.bold, color: Colors.white),
                              overflow: TextOverflow.ellipsis,
                              maxLines: 1,
                            ),
                          ),
                        );
                      },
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

  Widget _buildShimmer(double w) {
    final cw = (w - 48) / 2;
    return GridView.builder(
      padding: EdgeInsets.all(w * 0.04),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: w * 0.04,
        crossAxisSpacing: w * 0.04,
        childAspectRatio: 0.65,
      ),
      itemCount: 6,
      itemBuilder: (_, __) => Shimmer.fromColors(
        baseColor: Colors.grey[300]!,
        highlightColor: Colors.grey[100]!,
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(cw * 0.05),
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context, double w, double h) {
    return Center(
      child: Padding(
        padding: EdgeInsets.all(w * 0.04),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset(
              "Assets/empty-cart 1.png",
              width: w * 0.5,
              height: w * 0.5,
            ),
            SizedBox(height: h * 0.03),
            Text(
              S.of(context).noFavorites,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: w * 0.035, fontWeight: FontWeight.bold, color: KprimaryText),
            ),
            SizedBox(height: h * 0.01),
            Text(
              S.of(context).exclusiveOffer,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: w * 0.03, color: Colors.grey[700]),
            ),
            SizedBox(height: h * 0.02),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () {
                  Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => const HomeStructure()));
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: KprimaryColor,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                child: SizedBox(
                  height: w * 0.12,
                  child: Center(
                    child: Text(
                      S.of(context).browseProducts,
                      style: TextStyle(fontSize: w * 0.03, fontWeight: FontWeight.bold, color: SecoundColor),
                    ),
                  ),
                ),
              ),
            ),
            SizedBox(height: h * 0.15),
          ],
        ),
      ),
    );
  }
}