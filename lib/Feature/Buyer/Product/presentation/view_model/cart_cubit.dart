import 'package:dio/dio.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'dart:async';
import '../../../../../Core/Services/api_constants.dart';

class CartCubit extends Cubit<CartState> {
  final _cartUpdateController = StreamController<void>.broadcast();
  Stream<void> get cartUpdateStream => _cartUpdateController.stream;
  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  static const String _localCartIdsKey = 'local_cart_ids';
  static const String _localSellerIdKey = 'local_seller_id';
  CartCubit()
    : super(
        CartState(
          cartIds: {},
          serverCartIds: {},
          currentSellerId: null,
          isLoading: false,
          errorMessage: null,
        ),
      ) {
    print('🏗️ CartCubit CREATED - Initial state: ${_stateToString()}');
    _loadLocalCartData();
    fetchServerCart();
  }
  @override
  Future<void> close() {
    print('🔚 CartCubit CLOSED');
    _cartUpdateController.close();
    return super.close();
  }

  Future<void> _saveLocalCartData() async {
    print('💾 _saveLocalCartData STARTED');
    try {
      if (state.cartIds.isNotEmpty) {
        final idsString = state.cartIds.join(',');
        await _storage.write(key: _localCartIdsKey, value: idsString);
        print('💾 Saved cart IDs: $idsString');
      } else {
        await _storage.delete(key: _localCartIdsKey);
        print('💾 Deleted local cart IDs (empty)');
      }

      if (state.currentSellerId != null) {
        await _storage.write(
          key: _localSellerIdKey,
          value: state.currentSellerId.toString(),
        );
        print('💾 Saved seller ID: ${state.currentSellerId}');
      } else {
        await _storage.delete(key: _localSellerIdKey);
        print('💾 Deleted seller ID (null)');
      }

      print(
        '✅ Local cart data saved: ${state.cartIds.length} items, seller: ${state.currentSellerId}',
      );
    } catch (e) {
      print('❌ Error saving local cart data: $e');
    }
  }

  Future<void> _loadLocalCartData() async {
    print('📂 _loadLocalCartData STARTED');
    try {
      final idsString = await _storage.read(key: _localCartIdsKey);
      Set<int> savedCartIds = {};

      if (idsString != null && idsString.isNotEmpty) {
        savedCartIds = idsString
            .split(',')
            .map((e) => int.tryParse(e))
            .whereType<int>()
            .toSet();
        print('📂 Found saved cart IDs: $idsString');
      } else {
        print('📂 No saved cart IDs found');
      }

      final savedSellerIdStr = await _storage.read(key: _localSellerIdKey);
      int? savedSellerId = savedSellerIdStr != null
          ? int.tryParse(savedSellerIdStr)
          : null;
      print('📂 Found saved seller ID: $savedSellerId');

      if (savedCartIds.isNotEmpty) {
        emit(
          state.copyWith(cartIds: savedCartIds, currentSellerId: savedSellerId),
        );
        print('📤 EMIT after _loadLocalCartData - State: ${_stateToString()}');
        print(
          '✅ Local cart data loaded: ${savedCartIds.length} items, seller: $savedSellerId',
        );
      } else {
        print('📂 No local cart data to load');
      }
    } catch (e) {
      print('❌ Error loading local cart data: $e');
    }
  }

  // ==================== مزامنة مع السيرفر ====================

  Future<void> fetchServerCart() async {
    print('🔄 fetchServerCart STARTED');
    try {
      final token = await _storage.read(key: 'user_token');
      if (token == null) {
        print('⚠️ No user token found, skipping server fetch');
        return;
      }
      print('🔑 Token found, fetching from server...');

      final dio = Dio();
      dio.options.headers = {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
      };

      final response = await dio.get(
        '${ApiConstants.baseUrl}/user/show-my-cart',
        options: Options(validateStatus: (status) => status! < 500),
      );

      print('📊 Fetch server cart - Status: ${response.statusCode}');

      if (response.statusCode == 200 && response.data['data'] != null) {
        final cartData = response.data['data'];
        final cartItems = cartData['items'] as List? ?? [];
        final serverIds = <int>{};

        print('📦 Server returned ${cartItems.length} items');

        for (var item in cartItems) {
          final id = item['product_id'] ?? item['id'];
          if (id != null) {
            final productId = int.tryParse(id.toString()) ?? 0;
            if (productId != 0) {
              serverIds.add(productId);
              print('  - Product ID: $productId');
            }
          }
        }

        final mergedCartIds = Set<int>.from(serverIds);

        int? inferredSellerId;
        if (cartItems.isNotEmpty) {
          final firstItem = cartItems.first;
          final sellerId = firstItem['saller_id'] ?? firstItem['seller_id'];
          if (sellerId != null) {
            inferredSellerId = int.tryParse(sellerId.toString());
            print('🏪 Inferred seller ID from server: $inferredSellerId');
          }
        }

        emit(
          state.copyWith(
            serverCartIds: serverIds,
            cartIds: mergedCartIds,
            currentSellerId: inferredSellerId ?? state.currentSellerId,
          ),
        );
        print(
          '📤 EMIT after fetchServerCart (200) - State: ${_stateToString()}',
        );

        await _saveLocalCartData();
        print('✅ Server cart fetched: ${serverIds.length} items');

        // ✅ إرسال إشعار بعد جلب البيانات من السيرفر
        _cartUpdateController.add(null);
        print('📢 Notification sent via cartUpdateStream');
      } else if (response.statusCode == 404) {
        print('🛒 Cart is empty (404)');
        emit(
          state.copyWith(serverCartIds: {}, cartIds: {}, currentSellerId: null),
        );
        print(
          '📤 EMIT after fetchServerCart (404) - State: ${_stateToString()}',
        );

        await _saveLocalCartData();
        _cartUpdateController.add(null);
        print('📢 Notification sent via cartUpdateStream');
      } else {
        print('⚠️ Unexpected status code: ${response.statusCode}');
        emit(state.copyWith(serverCartIds: {}));
        print(
          '📤 EMIT after fetchServerCart (unexpected) - State: ${_stateToString()}',
        );
      }
    } catch (e) {
      print('❌ Error fetching server cart: $e');
      emit(state.copyWith(serverCartIds: {}));
      print(
        '📤 EMIT after fetchServerCart (error) - State: ${_stateToString()}',
      );
    }
  }

  bool isProductInServerCart(int productId) {
    final result = state.serverCartIds.contains(productId);
    print('🔍 isProductInServerCart($productId): $result');
    return result;
  }

  bool isProductInLocalCart(int productId) {
    final result = state.cartIds.contains(productId);
    print('🔍 isProductInLocalCart($productId): $result');
    return result;
  }

  // ==================== إضافة/إزالة منتج ====================

  Future<void> toggleCartWithApi(
    int productId,
    Map<String, dynamic> productData,
  ) async {
    print('🔄 toggleCartWithApi STARTED - Product ID: $productId');
    print('📦 Product data: $productData');

    final productSellerId = _parseSellerId(
      productData['saller_id'] ?? productData['seller_id'],
    );

    print(
      '🏪 Product seller ID: $productSellerId, Current seller in state: ${state.currentSellerId}',
    );

    if (state.currentSellerId != null &&
        state.currentSellerId != productSellerId &&
        state.cartIds.isNotEmpty) {
      emit(
        state.copyWith(
          errorMessage: 'Cannot mix products from different sellers',
        ),
      );
      return;
    }

    emit(state.copyWith(isLoading: true, errorMessage: null));

    try {
      final token = await _storage.read(key: 'user_token');
      if (token == null) {
        emit(
          state.copyWith(isLoading: false, errorMessage: 'User not logged in'),
        );
        return;
      }

      final dio = Dio();
      dio.options.headers = {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
      };

      final url = '${ApiConstants.baseUrl}/user/add-to-cart';
      final Map<String, dynamic> body = {
        "product_id": productId,
        "quantity": 1,
      };
      final sellerId = productData['saller_id'] ?? productData['seller_id'];
      if (sellerId != null) {
        body['seller_id'] = sellerId;
      }
      if (productData['variant_id'] != null) {
        body['variant_id'] = productData['variant_id'];
      }
      if (productData['color_id'] != null) {
        body['color_id'] = productData['color_id'];
      }
      print('🌐 POST to $url');
      print('📤 BODY: $body');
      final response = await dio.post(
        url,
        data: body,
        options: Options(validateStatus: (_) => true),
      );
      print('📊 API Response status: ${response.statusCode}');
      print('📊 Response data: ${response.data}');

      /// ✅ SUCCESS
      if (response.statusCode == 200 || response.statusCode == 201) {
        final newCartIds = Set<int>.from(state.cartIds);
        final isCurrentlyInCart = newCartIds.contains(productId);

        if (isCurrentlyInCart) {
          newCartIds.remove(productId);
          print('✅ Product $productId REMOVED');
        } else {
          newCartIds.add(productId);
          print('✅ Product $productId ADDED');
        }
        emit(
          state.copyWith(
            cartIds: newCartIds,
            currentSellerId: productSellerId ?? state.currentSellerId,
            isLoading: false,
            errorMessage: null,
          ),
        );
        await _saveLocalCartData();
        await fetchServerCart();
      } else {
        /// 🔴 أي مشكلة = out of stock
        emit(state.copyWith(isLoading: false, errorMessage: 'out of stock'));
      }
    } catch (e) {
      print('❌ ERROR: $e');

      emit(state.copyWith(isLoading: false, errorMessage: 'out of stock'));
    }
  }
  // ==================== حذف منتج ====================

  Future<void> removeProduct(int productId) async {
    print('🗑️ removeProduct STARTED - Product ID: $productId');
    print('📋 Current cart IDs before removal: ${state.cartIds}');
    final newCartIds = Set<int>.from(state.cartIds)..remove(productId);
    final newServerIds = Set<int>.from(state.serverCartIds)..remove(productId);

    print('📋 Cart IDs after removal: $newCartIds');

    int? newSellerId = state.currentSellerId;
    if (newCartIds.isEmpty) {
      newSellerId = null;
      print('🛒 Cart is now empty, resetting seller');
    }

    emit(
      state.copyWith(
        cartIds: newCartIds,
        serverCartIds: newServerIds,
        currentSellerId: newSellerId,
      ),
    );
    print('📤 EMIT after removeProduct - State: ${_stateToString()}');
    await _saveLocalCartData();

    // ✅ إرسال إشعار فوري
    _cartUpdateController.add(null);
    print('📢 Notification sent via cartUpdateStream');

    print(
      '✅ Product $productId removed locally, remaining: ${newCartIds.length} items',
    );
    print('🔄 Fetching server cart to verify...');
    await fetchServerCart();
  }

  // ==================== تنظيف السلة بعد الشراء ====================

  Future<void> clearCartAfterPurchase() async {
    print('🛒 clearCartAfterPurchase STARTED');
    emit(
      state.copyWith(
        cartIds: {},
        serverCartIds: {},
        currentSellerId: null,
        isLoading: false,
        errorMessage: null,
        clearSeller: true,
      ),
    );
    print('📤 EMIT after clearCartAfterPurchase - State: ${_stateToString()}');

    await _saveLocalCartData();

    // ✅ إرسال إشعار فوري
    _cartUpdateController.add(null);
    print('📢 Notification sent via cartUpdateStream');

    print('✅ Cart cleared locally after purchase');

    // ✅ لا fetchServerCart() هنا - سيتم الجلب عند الدخول للصفحة
  }

  // ==================== إعادة تعيين السلة ====================

  Future<void> hardResetCart() async {
    print('🔴 hardResetCart STARTED');

    emit(
      state.copyWith(
        cartIds: {},
        serverCartIds: {},
        currentSellerId: null,
        isLoading: false,
        errorMessage: null,
        clearSeller: true,
      ),
    );
    print('📤 EMIT after hardResetCart - State: ${_stateToString()}');

    await _saveLocalCartData();
    _cartUpdateController.add(null);
    print('📢 Notification sent via cartUpdateStream');

    print('✅ Hard reset cart completed');
  }

  // ==================== تنظيف السلة ====================

  Future<void> clearCart() async {
    print('🗑️ clearCart STARTED');
    emit(
      state.copyWith(
        cartIds: {},
        serverCartIds: {},
        currentSellerId: null,
        clearSeller: true,
      ),
    );
    print('📤 EMIT after clearCart - State: ${_stateToString()}');
    await _saveLocalCartData();
    _cartUpdateController.add(null);
    print('📢 Notification sent via cartUpdateStream');

    print('✅ Cart cleared locally');
  }

  // ==================== تحديث البائع ====================

  void updateSellerId(int? sellerId) {
    print('🏪 updateSellerId called with: $sellerId');
    emit(state.copyWith(currentSellerId: sellerId));
    print('📤 EMIT after updateSellerId - State: ${_stateToString()}');
    _saveLocalCartData();
  }

  // ==================== دوال مساعدة ====================

  bool get isCartEmpty {
    final empty = state.cartIds.isEmpty;
    print('🔍 isCartEmpty: $empty');
    return empty;
  }

  int get cartItemsCount {
    final count = state.cartIds.length;
    print('🔍 cartItemsCount: $count');
    return count;
  }

  int? _parseSellerId(dynamic sellerId) {
    if (sellerId == null) return null;
    if (sellerId is int) return sellerId;
    if (sellerId is String) return int.tryParse(sellerId);
    return null;
  }

  // Helper method to print state details
  String _stateToString() {
    return 'CartState(cartIds: ${state.cartIds}, serverCartIds: ${state.serverCartIds}, currentSellerId: ${state.currentSellerId}, isLoading: ${state.isLoading}, errorMessage: ${state.errorMessage})';
  }
}

class CartState {
  final Set<int> cartIds;
  final Set<int> serverCartIds;
  final int? currentSellerId;
  final bool isLoading;
  final String? errorMessage;

  CartState({
    required this.cartIds,
    this.serverCartIds = const {},
    required this.currentSellerId,
    this.isLoading = false,
    this.errorMessage,
  });

  CartState copyWith({
    Set<int>? cartIds,
    Set<int>? serverCartIds,
    int? currentSellerId,
    bool? isLoading,
    String? errorMessage,
    bool clearSeller = false,
  }) {
    return CartState(
      cartIds: cartIds ?? this.cartIds,
      serverCartIds: serverCartIds ?? this.serverCartIds,
      currentSellerId: clearSeller
          ? null
          : (currentSellerId ?? this.currentSellerId),
      isLoading: isLoading ?? this.isLoading,
      errorMessage: errorMessage,
    );
  }
}
