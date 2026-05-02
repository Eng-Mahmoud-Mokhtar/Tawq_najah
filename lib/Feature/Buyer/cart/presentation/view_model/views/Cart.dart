import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shimmer/shimmer.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'dart:async';
import '../../../../../../Core/Services/api_constants.dart';
import '../../../../../../Core/Widgets/AppBar.dart';
import '../../../../../../Core/Widgets/buildImageError.dart';
import '../../../../../../Core/utiles/Colors.dart';
import '../../../../../../generated/l10n.dart';
import '../../../../Home/presentation/view_model/views/HomeStructure.dart';
import '../../../../Product/presentation/view_model/cart_cubit.dart';
import '../UserCartBloc.dart';
import '../UserCartState.dart';
import 'BuyOrder.dart';
import 'package:flutter/foundation.dart';


class CartPage extends StatelessWidget {
  const CartPage({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider(create: (context) => UserCartBloc()),
        BlocProvider.value(value: context.read<CartCubit>()),
      ],
      child: const _CartPageContent(),
    );
  }
}

class _CartPageContent extends StatefulWidget {
  const _CartPageContent({super.key});

  @override
  State<_CartPageContent> createState() => __CartPageContentState();
}

class __CartPageContentState extends State<_CartPageContent> {
  Map<String, dynamic>? _apiCartData;
  bool _isInitialLoading = true;
  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  late Dio _dio;
  late StreamSubscription _cartUpdateSubscription;
  late StreamSubscription _userCartUpdateSubscription;

  Dio _setupDio() {
    final dio = Dio(
      BaseOptions(
        baseUrl: ApiConstants.baseUrl,
        connectTimeout: const Duration(seconds: 30),
        receiveTimeout: const Duration(seconds: 30),
        validateStatus: (status) => true,
      ),
    );

    return dio;
  }

  @override
  void initState() {
    super.initState();
    _dio = _setupDio();
    _fetchCartDataFromAPI(showLoading: true);
    _cartUpdateSubscription = context.read<CartCubit>().cartUpdateStream.listen((_) {
      if (mounted) {
        _fetchCartDataFromAPI(showLoading: false);
      }
    });

    _userCartUpdateSubscription = context.read<UserCartBloc>().cartUpdateStream.listen((_) {
      if (mounted) {
        _fetchCartDataFromAPI(showLoading: false);
      }
    });
  }

  @override
  void dispose() {
    _cartUpdateSubscription.cancel();
    _userCartUpdateSubscription.cancel();
    super.dispose();
  }



  Future<void> _refreshCartData() async {
    await _fetchCartDataFromAPI(showLoading: true);
  }

  Future<void> _fetchCartDataFromAPI({bool showLoading = true}) async {
    if (!mounted) return;

    final cartBloc = context.read<UserCartBloc>();

    if (showLoading) {
      setState(() => _isInitialLoading = true);
      cartBloc.setLoading(true);
    }

    try {
      final token = await _storage.read(key: 'user_token');

      if (token == null) {
        if (showLoading) setState(() => _isInitialLoading = false);
        cartBloc.setLoading(false);
        cartBloc.setErrorMessage(S.of(context).pleaseLoginFirst);
        return;
      }
      final response = await _dio.get(
        '/user/show-my-cart',
        options: Options(
          headers: {
            'Authorization': 'Bearer $token',
            'Accept': 'application/json',
          },
        ),
      );

      if (response.statusCode == 404) {
        setState(() {
          _apiCartData = null;
          if (showLoading) _isInitialLoading = false;
        });
        cartBloc.setLoading(false);
        _updateBlocWithApiData(null);
        return;
      }

      if (response.statusCode == 200) {
        final responseData = response.data;

        if (responseData['status'] == 200) {
          final newApiData = responseData['data'];
          setState(() {
            _apiCartData = newApiData;
            if (showLoading) _isInitialLoading = false;
          });

          _updateBlocWithApiData(newApiData);
        } else {
          if (showLoading) setState(() => _isInitialLoading = false);
          cartBloc.setLoading(false);
        }
      } else {
        if (showLoading) setState(() => _isInitialLoading = false);
        cartBloc.setLoading(false);
      }
    } catch (e) {
      if (showLoading) setState(() => _isInitialLoading = false);
      cartBloc.setLoading(false);
    }
  }

  void _updateBlocWithApiData(Map<String, dynamic>? apiData) {
    if (!mounted) return;

    final cartBloc = context.read<UserCartBloc>();
    final List<Map<String, dynamic>> blocItems = [];

    if (apiData != null && apiData['items'] != null) {
      final items = apiData['items'] as List<dynamic>;

      for (var item in items) {
        try {
          final productPrice = double.tryParse(item['product_price']?.toString() ?? '0') ?? 0.0;
          final priceAfterDiscount = item['product_price_after_discount'] != null
              ? double.tryParse(item['product_price_after_discount'].toString())
              : null;

          blocItems.add({
            'api_data': item,
            'ad': {
              'id': item['product_id']?.toString() ?? '',
              'item_id': item['id_item']?.toString() ?? '',
              'name': item['product_name'] ?? S.of(context).unknown,
              'description': item['product_description'] ?? S.of(context).noDescription,
              'price': productPrice,
              'price_after_discount': priceAfterDiscount,
              'currency': item['product_currency'] ?? S.of(context).SYP,
              'images': item['image'] != null ? [item['image']] : [],
            },
            'quantity': item['quantity'] ?? 1,
          });
        } catch (e) {
          debugPrint("Error parsing cart item: $e");
        }
      }
    }

    double subtotal = 0.0;
    double shipping = 0.0;
    double total = 0.0;
    String currency = S.of(context).SYP;
    int cartId = 0;

    if (apiData != null) {
      subtotal = double.tryParse(apiData['price']?.toString() ?? '0') ?? 0.0;
      shipping = double.tryParse(apiData['fees']?.toString() ?? '0') ?? 0.0;
      total = double.tryParse(apiData['total']?.toString() ?? '0') ?? 0.0;

      if (apiData['currency'] != null && apiData['currency'].toString().isNotEmpty) {
        currency = apiData['currency'].toString();
      } else if (apiData['items'] != null && (apiData['items'] as List).isNotEmpty) {
        final firstItem = (apiData['items'] as List).first;
        currency = firstItem['product_currency']?.toString() ?? S.of(context).SYP;
      }

      cartId = int.tryParse(apiData['cart_id']?.toString() ?? '0') ?? 0;
    }
    if (shipping < 0) shipping = 0.0;
    cartBloc.updateCartData(
      items: blocItems,
      subtotal: subtotal,
      shipping: shipping,
      total: total,
      currency: currency,
      cartId: cartId,
    );
  }

  Future<void> _updateCartItemQuantity(
      int itemId,
      int newQuantity,
      bool isIncrement,
      ) async {
    if (!mounted) return;

    final cartBloc = context.read<UserCartBloc>();
    if (cartBloc.state.updatingItemId == itemId.toString()) return;
    cartBloc.setUpdatingItemId(itemId.toString());

    try {
      final token = await _storage.read(key: 'user_token');
      if (token == null) return;

      final response = await _dio.post(
        '/user/change-cart',
        data: FormData.fromMap({
          'item_id': itemId.toString(),
          'quantity': isIncrement ? 1 : -1,
        }),
        options: Options(headers: {
          'Authorization': 'Bearer $token',
        }),
      );

      if (response.statusCode == 200 &&
          response.data['status'] == 200) {
        await _fetchCartDataFromAPI(showLoading: false);

      } else {
        print('❌ FAILED item $itemId');
      }

    } catch (e) {
      print('❌ ERROR $e');
    }
    cartBloc.setUpdatingItemId(null);
  }

  Future<void> _removeCartItem(int itemId, int productId) async {
    if (!mounted) return;
    final cartBloc = context.read<UserCartBloc>();
    final cartCubit = context.read<CartCubit>();
    await cartBloc.removeItemFromServer(itemId.toString(), productId, cartCubit);
    await _fetchCartDataFromAPI(showLoading: false);
  }

  void _showErrorMessage(String message) {
    if (!mounted) return;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Text(
          S.of(context).error,
          style: const TextStyle(color: KprimaryText, fontWeight: FontWeight.bold),
        ),
        content: Text(message, style: const TextStyle(color: KprimaryText)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              S.of(context).ok,
              style: const TextStyle(color: KprimaryColor),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final screenHeight = MediaQuery.of(context).size.height;

    return BlocBuilder<UserCartBloc, UserCartState>(
      builder: (context, state) {
        if (state.errorMessage != null && state.errorMessage!.isNotEmpty) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _showErrorMessage(state.errorMessage!);
            context.read<UserCartBloc>().setErrorMessage(null);
          });
        }

        if (_isInitialLoading || state.isLoading) {
          return _buildLoadingState(screenWidth, screenHeight);
        }

        if (state.cartItems.isEmpty) {
          return _buildEmptyCartState(screenWidth, screenHeight);
        }

        return _buildCartContent(state, screenWidth, screenHeight);
      },
    );
  }

  Widget _buildLoadingState(double screenWidth, double screenHeight) {
    return Scaffold(
      backgroundColor: const Color(0xfffafafa),
      appBar: AppBarWithBottomB(title: S.of(context).Cart),
      body: SingleChildScrollView(
        padding: EdgeInsets.all(screenWidth * 0.04),
        child: Column(
          children: [
            ...List.generate(3, (index) => _buildShimmerCartItem(screenWidth, screenHeight)),
            SizedBox(height: screenHeight * 0.02),
            _buildShimmerCartSummary(screenWidth, screenHeight),
            SizedBox(height: screenHeight * 0.02),
            _buildShimmerCheckoutButton(screenWidth, screenHeight),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyCartState(double screenWidth, double screenHeight) {
    return Scaffold(
      backgroundColor: const Color(0xfffafafa),
      appBar: AppBarWithBottomB(title: S.of(context).Cart),
      body: Center(
        child: Padding(
          padding: EdgeInsets.all(screenWidth * 0.04),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Image.asset(
                "Assets/empty-cart 1.png",
                width: screenWidth * 0.5,
                height: screenWidth * 0.5,
                fit: BoxFit.contain,
              ),
              SizedBox(height: screenHeight * 0.03),
              Text(
                S.of(context).emptyCart,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: screenWidth * 0.035,
                  fontWeight: FontWeight.bold,
                  color: KprimaryText,
                ),
              ),
              SizedBox(height: screenHeight * 0.01),
              Text(
                S.of(context).browseAndShopNow,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: screenWidth * 0.03,
                  color: Colors.grey[700],
                ),
              ),
              SizedBox(height: screenHeight * 0.02),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    if (mounted) {
                      context.read<BottomNavBCubit>().setIndex(0);
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: KprimaryColor,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  child: SizedBox(
                    height: screenWidth * 0.12,
                    child: Center(
                      child: Text(
                        S.of(context).browseProducts,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: screenWidth * 0.03,
                          fontWeight: FontWeight.bold,
                          color: SecoundColor,
                        ),
                      ),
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

  Widget _buildCartContent(
      UserCartState state,
      double screenWidth,
      double screenHeight,
      ) {
    return Scaffold(
      backgroundColor: const Color(0xfffafafa),
      appBar: AppBarWithBottomB(title: S.of(context).Cart),
      body: Column(
        children: [
          Expanded(
            child: RefreshIndicator(
              onRefresh: _refreshCartData,
              color: KprimaryColor,
              child: ListView.builder(
                padding: EdgeInsets.all(screenWidth * 0.04),
                physics: const AlwaysScrollableScrollPhysics(),
                itemCount: state.cartItems.length,
                itemBuilder: (context, index) {
                  final cartItem = state.cartItems[index];
                  final itemId = cartItem['api_data']?['id_item'] as int?;
                  final productId = int.tryParse(cartItem['api_data']?['product_id']?.toString() ?? '0') ?? 0;
                  final originalQuantity = cartItem['quantity'] as int;
                  final currentQuantity = originalQuantity;
                  final isUpdating = state.updatingItemId == itemId?.toString();

                  if (itemId == null) return const SizedBox.shrink();

                  return Padding(
                    padding: EdgeInsets.symmetric(vertical: screenHeight * 0.005),
                    child: Stack(
                      children: [
                        Slidable(
                          key: ValueKey(itemId),
                          endActionPane: ActionPane(
                            motion: const DrawerMotion(),
                            extentRatio: 0.25,
                            children: [
                              SlidableAction(
                                onPressed: (_) {
                                  if (!state.isDeletingItem) {
                                    _showDeleteConfirmationDialog(context, itemId, productId);
                                  }
                                },
                                backgroundColor: state.isDeletingItem ? Colors.grey : Colors.red,
                                foregroundColor: Colors.white,
                                icon: Icons.delete,
                                label: S.of(context).delete,
                                borderRadius: BorderRadius.circular(screenWidth * 0.03),
                              ),
                            ],
                          ),
                          child: _CartItemCard(
                            cartItem: cartItem,
                            screenWidth: screenWidth,
                            screenHeight: screenHeight,
                            currentQuantity: currentQuantity,
                            isUpdating: isUpdating,
                            onDecrement: () {
                              if (currentQuantity > 1 && !isUpdating && !state.isDeletingItem) {
                                _updateCartItemQuantity(itemId, currentQuantity - 1, false);
                              }
                            },
                            onIncrement: () {
                              if (!isUpdating && !state.isDeletingItem) {
                                _updateCartItemQuantity(itemId, currentQuantity + 1, true);
                              }
                            },
                          ),
                        ),
                        if (state.isDeletingItem && state.updatingItemId == itemId.toString())
                          Positioned.fill(
                            child: Container(
                              color: Colors.white.withOpacity(0.8),
                              child: Center(
                                child: CircularProgressIndicator(color: KprimaryColor),
                              ),
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: screenWidth * 0.04,
              vertical: screenHeight * 0.02,
            ),
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: state.isDeletingItem ? null : () {
                  _navigateToCheckout(context, state.cartId);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: state.isDeletingItem ? Colors.grey : KprimaryColor,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  padding: EdgeInsets.symmetric(vertical: screenHeight * 0.015),
                ),
                child: Text(
                  S.of(context).Checkout,
                  style: TextStyle(
                    fontSize: screenWidth * 0.03,
                    fontWeight: FontWeight.bold,
                    color: SecoundColor,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildShimmerCartItem(double screenWidth, double screenHeight) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: screenHeight * 0.01),
      child: Container(
        margin: EdgeInsets.symmetric(vertical: screenHeight * 0.01),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(screenWidth * 0.03),
          color: Colors.white,
          boxShadow: [
            BoxShadow(
              color: Colors.grey.withOpacity(0.2),
              blurRadius: 5,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(screenWidth * 0.03),
          child: Container(
            color: Colors.white,
            child: Padding(
              padding: EdgeInsets.all(screenWidth * 0.04),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Shimmer.fromColors(
                    baseColor: Colors.grey[300]!,
                    highlightColor: Colors.grey[100]!,
                    child: Container(
                      width: screenWidth * 0.25,
                      height: screenWidth * 0.25,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(screenWidth * 0.02),
                        color: Colors.white,
                      ),
                    ),
                  ),
                  SizedBox(width: screenWidth * 0.04),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Shimmer.fromColors(
                          baseColor: Colors.grey[300]!,
                          highlightColor: Colors.grey[100]!,
                          child: Container(
                            width: screenWidth * 0.4,
                            height: screenHeight * 0.025,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(4),
                              color: Colors.white,
                            ),
                          ),
                        ),
                        SizedBox(height: screenHeight * 0.01),
                        Shimmer.fromColors(
                          baseColor: Colors.grey[300]!,
                          highlightColor: Colors.grey[100]!,
                          child: Container(
                            width: screenWidth * 0.5,
                            height: screenHeight * 0.02,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(4),
                              color: Colors.white,
                            ),
                          ),
                        ),
                        SizedBox(height: screenHeight * 0.01),
                        Shimmer.fromColors(
                          baseColor: Colors.grey[300]!,
                          highlightColor: Colors.grey[100]!,
                          child: Container(
                            width: screenWidth * 0.3,
                            height: screenHeight * 0.02,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(4),
                              color: Colors.white,
                            ),
                          ),
                        ),
                        SizedBox(height: screenHeight * 0.015),
                        Shimmer.fromColors(
                          baseColor: Colors.grey[300]!,
                          highlightColor: Colors.grey[100]!,
                          child: Row(
                            children: [
                              Container(
                                width: screenWidth * 0.25,
                                height: screenHeight * 0.02,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(4),
                                  color: Colors.white,
                                ),
                              ),
                              const Spacer(),
                              Container(
                                width: screenWidth * 0.2,
                                height: screenWidth * 0.07,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(screenWidth * 0.015),
                                  color: Colors.white,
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
          ),
        ),
      ),
    );
  }

  Widget _buildShimmerCartSummary(double screenWidth, double screenHeight) {
    return Shimmer.fromColors(
      baseColor: Colors.grey[300]!,
      highlightColor: Colors.grey[100]!,
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.all(screenWidth * 0.04),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(screenWidth * 0.03),
          boxShadow: [
            BoxShadow(
              color: Colors.grey.withOpacity(0.2),
              blurRadius: 5,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          children: [
            SizedBox(height: screenHeight * 0.01),
            Container(
              width: double.infinity,
              height: screenHeight * 0.02,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(4),
                color: Colors.white,
              ),
            ),
            SizedBox(height: screenHeight * 0.015),
            Container(
              width: double.infinity,
              height: screenHeight * 0.02,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(4),
                color: Colors.white,
              ),
            ),
            SizedBox(height: screenHeight * 0.02),
            Container(
              width: double.infinity,
              height: 1,
              color: Colors.grey[300],
            ),
            SizedBox(height: screenHeight * 0.02),
            Container(
              width: double.infinity,
              height: screenHeight * 0.025,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(4),
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildShimmerCheckoutButton(double screenWidth, double screenHeight) {
    return Shimmer.fromColors(
      baseColor: Colors.grey[300]!,
      highlightColor: Colors.grey[100]!,
      child: Container(
        padding: EdgeInsets.all(screenWidth * 0.04),
        color: Colors.white,
        child: Container(
          width: double.infinity,
          height: screenHeight * 0.06,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
          ),
        ),
      ),
    );
  }

  void _showDeleteConfirmationDialog(BuildContext context, int itemId, int productId) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Text(
          S.of(context).deleteConfirmation,
          style: const TextStyle(color: KprimaryText, fontWeight: FontWeight.bold),
        ),
        content: Text(
          S.of(context).deleteItemConfirmation,
          style: const TextStyle(color: KprimaryText),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              S.of(context).cancel,
              style: const TextStyle(color: KprimaryText),
            ),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _removeCartItem(itemId, productId);
            },
            child: Text(
              S.of(context).delete,
              style: const TextStyle(color: Colors.red),
            ),
          ),
        ],
      ),
    );
  }

  void _navigateToCheckout(BuildContext context, int cartId) {
    final state = context.read<UserCartBloc>().state;

    if (state.cartItems.isEmpty) {
      _showErrorMessage(S.of(context).cartIsEmpty);
      return;
    }
    try {
      final checkoutData = {
        'items': state.cartItems,
        'subtotal': state.subtotal,
        'shippingCost': state.shipping,
        'total': state.total,
        'currency': state.currency,
        'cart_id': cartId,
        'api_data': _apiCartData,
      };

      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => BuyOrder(productData: checkoutData),
        ),
      ).then((value) async {
        await _fetchCartDataFromAPI(showLoading: true);
        await context.read<CartCubit>().fetchServerCart();
      });
    } catch (e) {
      if (mounted) {
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            backgroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            title: Text(
              S.of(context).error,
              style: const TextStyle(color: KprimaryText, fontWeight: FontWeight.bold),
            ),
            content: Text(
              S.of(context).errorNavigatingToCheckout,
              style: const TextStyle(color: KprimaryText),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(
                  S.of(context).ok,
                  style: const TextStyle(color: KprimaryColor),
                ),
              ),
            ],
          ),
        );
      }
    }
  }
}

class _CartItemCard extends StatelessWidget {
  final Map<String, dynamic> cartItem;
  final double screenWidth;
  final double screenHeight;
  final int currentQuantity;
  final bool isUpdating;
  final VoidCallback onDecrement;
  final VoidCallback onIncrement;

  const _CartItemCard({
    required this.cartItem,
    required this.screenWidth,
    required this.screenHeight,
    required this.currentQuantity,
    required this.isUpdating,
    required this.onDecrement,
    required this.onIncrement,
  });

  @override
  Widget build(BuildContext context) {
    final ad = cartItem['ad'] as Map<String, dynamic>;
    final currentPrice = double.tryParse(
      (ad['price_after_discount'] ?? ad['price']).toString(),
    ) ??
        0.0;

    final originalPrice = ad['price_after_discount'] != null
        ? double.tryParse(ad['price'].toString()) ?? 0.0
        : null;

    final currency = ad['currency'] ?? S.of(context).SYP;

    final hasImage = ad['images'] != null &&
        ad['images'].isNotEmpty &&
        ad['images'][0] != null &&
        ad['images'][0].toString().isNotEmpty;

    final double totalItemPrice = currentPrice * currentQuantity;
    final double? totalOriginalPrice =
    originalPrice != null ? originalPrice * currentQuantity : null;

    // حساب نسبة الخصم
    final bool hasDiscount = originalPrice != null && originalPrice > currentPrice;
    final double discountPercentage = hasDiscount
        ? ((originalPrice - currentPrice) / originalPrice * 100)
        : 0.0;

    return Container(
      margin: EdgeInsets.symmetric(vertical: screenHeight * 0.01),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(screenWidth * 0.03),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.2),
            blurRadius: 5,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(screenWidth * 0.03),
        child: Container(
          color: Colors.white,
          child: Padding(
            padding: EdgeInsets.all(screenWidth * 0.04),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Image
                Container(
                  width: screenWidth * 0.25,
                  height: screenWidth * 0.25,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(screenWidth * 0.02),
                    color: Colors.grey[200],
                  ),
                  child: hasImage
                      ? ClipRRect(
                    borderRadius: BorderRadius.circular(screenWidth * 0.02),
                    child: CachedNetworkImage(
                      imageUrl: ad['images'][0].toString(),
                      fit: BoxFit.cover,
                      placeholder: (context, url) => Shimmer.fromColors(
                        baseColor: Colors.grey[300]!,
                        highlightColor: Colors.grey[100]!,
                        child: Container(color: Colors.white),
                      ),
                      errorWidget: (context, url, error) => buildImageErrorPlaceholder(
                        context,
                        screenWidth * 0.25,
                        screenWidth * 0.25,
                      ),
                    ),
                  )
                      : Center(
                    child: Icon(
                      Icons.shopping_cart,
                      size: screenWidth * 0.1,
                      color: Colors.grey[400],
                    ),
                  ),
                ),

                SizedBox(width: screenWidth * 0.04),

                // Details
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(height: screenHeight * 0.01),

                      Text(
                        ad['name'] ?? S.of(context).unknown,
                        style: TextStyle(
                          fontSize: screenWidth * 0.035,
                          fontWeight: FontWeight.bold,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),

                      SizedBox(height: screenHeight * 0.01),

                      Text(
                        ad['description'] ?? S.of(context).noDescription,
                        style: TextStyle(
                          fontSize: screenWidth * 0.03,
                          color: Colors.grey[700],
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),

                      SizedBox(height: screenHeight * 0.01),

                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // ================= PRICE SECTION =================
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // السعر الحالي (بعد الخصم)
                                Text(
                                  "${totalItemPrice.toStringAsFixed(2)} $currency",
                                  style: TextStyle(
                                    fontSize: screenWidth * 0.04,
                                    fontWeight: FontWeight.bold,
                                    color: const Color(0xffFF580E),
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),

                                // السعر الأصلي مع خط (إذا كان هناك خصم)
                                if (hasDiscount) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    "${totalOriginalPrice!.toStringAsFixed(2)} $currency",
                                    style: TextStyle(
                                      fontSize: screenWidth * 0.03,
                                      color: Colors.grey[600],
                                      decoration: TextDecoration.lineThrough,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],

                                // نسبة الخصم (إذا كان هناك خصم)
                                if (hasDiscount) ...[
                                  const SizedBox(height: 4),
                                  Container(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: screenWidth * 0.02,
                                      vertical: screenHeight * 0.002,
                                    ),
                                    decoration: BoxDecoration(
                                      color: KprimaryColor.withOpacity(0.1),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      "${discountPercentage.toStringAsFixed(0)}% ${S.of(context).discount}",
                                      style: TextStyle(
                                        fontSize: screenWidth * 0.025,
                                        color: KprimaryColor,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),

                          SizedBox(width: screenWidth * 0.02),

                          // ================= CONTROLS =================
                          IgnorePointer(
                            ignoring: isUpdating,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                // MINUS
                                GestureDetector(
                                  onTap: (currentQuantity > 1) ? onDecrement : null,
                                  child: Container(
                                    width: screenWidth * 0.075,
                                    height: screenWidth * 0.075,
                                    decoration: BoxDecoration(
                                      color: isUpdating ? Colors.grey[300] : Colors.grey[200],
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Center(
                                      child: Icon(
                                        Icons.remove,
                                        color: (currentQuantity > 1 && !isUpdating)
                                            ? Colors.black
                                            : Colors.grey,
                                        size: screenWidth * 0.04,
                                      ),
                                    ),
                                  ),
                                ),

                                SizedBox(width: screenWidth * 0.015),

                                // QUANTITY
                                Container(
                                  constraints: BoxConstraints(
                                    minWidth: screenWidth * 0.07,
                                  ),
                                  padding: EdgeInsets.symmetric(
                                    horizontal: screenWidth * 0.02,
                                  ),
                                  child: Text(
                                    "$currentQuantity",
                                    textAlign: TextAlign.center,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: screenWidth * 0.035,
                                      fontWeight: FontWeight.bold,
                                      color: KprimaryText,
                                    ),
                                  ),
                                ),

                                SizedBox(width: screenWidth * 0.015),

                                // PLUS
                                GestureDetector(
                                  onTap: !isUpdating ? onIncrement : null,
                                  child: Container(
                                    width: screenWidth * 0.075,
                                    height: screenWidth * 0.075,
                                    decoration: BoxDecoration(
                                      color: isUpdating ? Colors.grey[300] : Colors.grey[200],
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Center(
                                      child: Icon(
                                        Icons.add,
                                        color: !isUpdating ? Colors.black : Colors.grey,
                                        size: screenWidth * 0.04,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}