import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:bloc/bloc.dart';
import '../../../../../Core/Services/api_constants.dart';
import '../../../Product/presentation/view_model/cart_cubit.dart';
import 'UserCartState.dart';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class UserCartBloc extends Cubit<UserCartState> {
  final _cartUpdateController = StreamController<void>.broadcast();
  Stream<void> get cartUpdateStream => _cartUpdateController.stream;

  UserCartBloc() : super(UserCartState(cartItems: []));
  final FlutterSecureStorage _storage = const FlutterSecureStorage();

  @override
  Future<void> close() {
    _cartUpdateController.close();
    return super.close();
  }

  // ================= STATE =================
  void setLoading(bool isLoading) {
    emit(state.copyWith(isLoading: isLoading));
  }

  void setProcessing(bool isProcessing) {
    emit(state.copyWith(isProcessing: isProcessing));
  }

  void setErrorMessage(String? errorMessage) {
    emit(state.copyWith(errorMessage: errorMessage));
  }

  void setUpdatingItemId(String? itemId) {
    emit(state.copyWith(updatingItemId: itemId));
  }

  void setDeletingItem(bool isDeleting) {
    emit(state.copyWith(isDeletingItem: isDeleting));
  }

  // ================= CLEAR =================
  void clearCart() {
    emit(state.copyWith(
      cartItems: [],
      subtotal: 0.0,
      shipping: 0.0,
      total: 0.0,
      currency: '',
      cartId: 0,
      isLoading: false,
      isProcessing: false,
      errorMessage: null,
      updatingItemId: null,
      isDeletingItem: false,
    ));
  }

  Future<void> clearCartAfterPurchase(CartCubit cartCubit) async {
    clearCart();
    await cartCubit.clearCartAfterPurchase();
    _cartUpdateController.add(null);
  }

  Future<void> refreshCartFromServer() async {
    _cartUpdateController.add(null);
  }

  void updateCartData({
    required List<Map<String, dynamic>> items,
    required double subtotal,
    required double shipping,
    required double total,
    required String currency,
    required int cartId,
  }) {
    emit(state.copyWith(
      cartItems: items,
      subtotal: subtotal,
      shipping: shipping,
      total: total,
      currency: currency,
      cartId: cartId,
      isLoading: false,
      errorMessage: null,
      updatingItemId: null,
      isDeletingItem: false,
    ));
  }

  void updateItemQuantity(String itemId, int newQuantity) {
    debugPrint("⚠️ Local updateItemQuantity disabled");
  }

  void removeItem(String itemId) {
    debugPrint("⚠️ Local removeItem disabled");
  }

  void restoreItem(String itemId, int quantity) {
    debugPrint("⚠️ Local restoreItem disabled");
  }

  void addNewItemToCart(Map<String, dynamic> newItem) {
    debugPrint("⚠️ Local addNewItemToCart disabled");
  }

  // ================= HELPERS =================
  Set<int> getProductIds() {
    final Set<int> productIds = {};
    for (var item in state.cartItems) {
      try {
        final idStr = item['api_data']?['product_id']?.toString();
        final id = idStr != null ? int.tryParse(idStr) : null;
        if (id != null) productIds.add(id);
      } catch (e) {
        debugPrint('⚠️ Error parsing product id: $e');
      }
    }
    return productIds;
  }

  bool get isCartEmpty => state.cartItems.isEmpty;
  int? get cartIdSafe => state.cartId == 0 ? null : state.cartId;

  Future<void> removeItemFromServer(
      String itemId,
      int productId,
      CartCubit cartCubit,
      ) async {
    setDeletingItem(true);
    setUpdatingItemId(itemId);
    try {
      final token = await _storage.read(key: 'user_token');
      if (token == null) {
        setDeletingItem(false);
        setUpdatingItemId(null);
        return;
      }

      final dio = Dio();
      dio.options.headers = {'Authorization': 'Bearer $token'};

      final response = await dio.delete(
        '${ApiConstants.baseUrl}/user/remove-from-cart/$itemId',
        options: Options(validateStatus: (status) => true),
      );

      print('🗑️ Delete response status: ${response.statusCode}');

      if (response.statusCode == 200) {
        await cartCubit.removeProduct(productId);
        print('✅ Item $itemId removed successfully');
      } else {
        debugPrint('❌ Failed to remove from server: ${response.data}');
        setErrorMessage('Failed to remove item from server');
        await cartCubit.fetchServerCart();
      }
    } catch (e) {
      debugPrint('⚠️ Error removing item: $e');
      setErrorMessage('Error removing item');
      await cartCubit.fetchServerCart();
    }
    setDeletingItem(false);
    setUpdatingItemId(null);
    _cartUpdateController.add(null);
  }
}
