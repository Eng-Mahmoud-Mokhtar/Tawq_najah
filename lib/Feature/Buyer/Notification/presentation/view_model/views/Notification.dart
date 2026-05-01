import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:shimmer/shimmer.dart';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import '../../../../../../Core/Services/api_constants.dart';
import '../../../../../../Core/Widgets/AppBar.dart';
import '../../../../../../Core/utiles/Colors.dart';
import '../../../../../../generated/l10n.dart';
import '../../../../Home/presentation/view_model/views/HomeStructure.dart';

class SecureStorageHelper {
  static const FlutterSecureStorage _storage = FlutterSecureStorage();
  static const String _keyUserToken = 'user_token';
  static const String _keyFCMToken = 'fcm_token';

  static Future<String?> getUserToken() async {
    try {
      return await _storage.read(key: _keyUserToken);
    } catch (e) {
      print('❌ Error reading token: $e');
      return null;
    }
  }

  static Future<void> saveFCMToken(String token) async {
    try {
      await _storage.write(key: _keyFCMToken, value: token);
    } catch (e) {
      print('❌ Error saving FCM token: $e');
    }
  }

  static Future<String?> getFCMToken() async {
    try {
      return await _storage.read(key: _keyFCMToken);
    } catch (e) {
      print('❌ Error reading FCM token: $e');
      return null;
    }
  }
}

class NotificationModel {
  final int id;
  final String title;
  final String body;
  final int? orderId;
  final String? orderNumber;
  bool isRead;
  final DateTime createdAt;

  NotificationModel.fromFCM({
    required this.title,
    required this.body,
    this.orderId,
    this.orderNumber,
    this.isRead = false,
    required this.createdAt,
  }) : id = DateTime.now().millisecondsSinceEpoch;

  NotificationModel({
    required this.id,
    required this.title,
    required this.body,
    this.orderId,
    this.orderNumber,
    required this.isRead,
    required this.createdAt,
  });

  factory NotificationModel.fromJson(Map<String, dynamic> json) {
    return NotificationModel(
      id: json['id'] ?? DateTime.now().millisecondsSinceEpoch,
      title: json['title'] ?? '',
      body: json['body'] ?? '',
      orderId: json['order_id'],
      orderNumber: json['order_number']?.toString(),
      isRead: json['is_read'] == 1 || json['is_read'] == true,
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'].toString().replaceAll(' ', 'T')).toLocal()
          : DateTime.now(),
    );
  }

  String get formattedDateTime {
    final date = createdAt;
    final hour = date.hour;
    final minute = date.minute.toString().padLeft(2, '0');
    final isPM = date.hour >= 12;
    final hour12 = date.hour % 12 == 0 ? 12 : date.hour % 12;
    final period = isPM ? 'م' : 'ص';
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    final year = date.year;
    return '$hour12:$minute $period | $day/$month/$year';
  }
}

class NotificationRepository {
  final Dio _dio = Dio();

  Future<bool> registerDeviceToken(String fcmToken) async {
    try {
      String? token = await SecureStorageHelper.getUserToken();
      if (token == null || token.isEmpty) {
        print('❌ Cannot register device token: User not authenticated');
        return false;
      }

      final response = await _dio.post(
        '${ApiConstants.baseUrl}/register-device-token',
        data: {
          'fcm_token': fcmToken,
          'type': 'flutter',
        },
        options: Options(
          headers: {
            'Authorization': 'Bearer $token',
            'Accept': 'application/json',
            'Content-Type': 'application/json',
          },
        ),
      );

      if (response.statusCode == 200 && response.data['status'] == 200) {
        print('✅ Device token registered successfully');
        return true;
      } else {
        print('❌ Failed to register device token: ${response.data}');
        return false;
      }
    } catch (e) {
      print('❌ Error registering device token: $e');
      return false;
    }
  }

  Future<List<NotificationModel>> fetchNotifications() async {
    try {
      String? token = await SecureStorageHelper.getUserToken();
      if (token == null || token.isEmpty) {
        throw Exception('User not authenticated');
      }

      final response = await _dio.get(
        '${ApiConstants.baseUrl}/notifications',
        options: Options(
          headers: {
            'Authorization': 'Bearer $token',
            'Accept': 'application/json',
          },
        ),
      );

      if (response.statusCode == 200 && response.data['status'] == 200) {
        List<dynamic> data = response.data['data'] ?? [];
        return data.map((json) => NotificationModel.fromJson(json)).toList();
      } else {
        throw Exception('Failed to load notifications');
      }
    } catch (e) {
      print('❌ Error fetching notifications: $e');
      throw e;
    }
  }

  Future<int> fetchUnreadCount() async {
    try {
      String? token = await SecureStorageHelper.getUserToken();
      if (token == null || token.isEmpty) {
        return 0;
      }

      final response = await _dio.get(
        '${ApiConstants.baseUrl}/count-unread-notifications',
        options: Options(
          headers: {
            'Authorization': 'Bearer $token',
            'Accept': 'application/json',
          },
        ),
      );

      if (response.statusCode == 200 && response.data['status'] == 200) {
        return response.data['data']['unread_count'] ?? 0;
      } else {
        return 0;
      }
    } catch (e) {
      print('❌ Error fetching unread count: $e');
      return 0;
    }
  }

  Future<bool> markAllAsRead() async {
    try {
      String? token = await SecureStorageHelper.getUserToken();
      if (token == null || token.isEmpty) {
        throw Exception('User not authenticated');
      }

      final response = await _dio.get(
        '${ApiConstants.baseUrl}/read-notifications',
        options: Options(
          headers: {
            'Authorization': 'Bearer $token',
            'Accept': 'application/json',
          },
        ),
      );

      if (response.statusCode == 200 && response.data['status'] == 200) {
        print('✅ All notifications marked as read');
        return true;
      } else {
        throw Exception('Failed to mark all as read');
      }
    } catch (e) {
      print('❌ Error marking all as read: $e');
      return false;
    }
  }

  Future<bool> deleteNotification(int notificationId) async {
    try {
      String? token = await SecureStorageHelper.getUserToken();
      if (token == null || token.isEmpty) {
        throw Exception('User not authenticated');
      }

      final response = await _dio.delete(
        '${ApiConstants.baseUrl}/delete-notifications/$notificationId',
        options: Options(
          headers: {
            'Authorization': 'Bearer $token',
            'Accept': 'application/json',
          },
        ),
      );

      if (response.statusCode == 200 && response.data['status'] == 200) {
        print('✅ Notification $notificationId deleted');
        return true;
      } else {
        throw Exception('Failed to delete notification');
      }
    } catch (e) {
      print('❌ Error deleting notification: $e');
      return false;
    }
  }
}

// ==================== STATES ====================
abstract class NotificationState {}

class NotificationInitial extends NotificationState {}

class NotificationLoading extends NotificationState {}

class NotificationLoaded extends NotificationState {
  final List<NotificationModel> notifications;
  NotificationLoaded(this.notifications);
}

class NotificationError extends NotificationState {
  final String message;
  NotificationError(this.message);
}

class NotificationOperationLoading extends NotificationState {}

class NotificationOperationSuccess extends NotificationState {
  final String message;
  NotificationOperationSuccess(this.message);
}

// ==================== CUBIT ====================
class NotificationCubit extends Cubit<NotificationState> {
  final NotificationRepository _repository;
  List<NotificationModel> _cachedNotifications = [];

  NotificationCubit(this._repository) : super(NotificationInitial());

  Future<void> registerDeviceToken(String token) async {
    await _repository.registerDeviceToken(token);
  }

  void addExistingNotification(NotificationModel notification) {
    _cachedNotifications.insert(0, notification);
    final List<NotificationModel> updatedList = List<NotificationModel>.from(_cachedNotifications);
    _cachedNotifications = updatedList;
    emit(NotificationLoaded(updatedList));
    print('✅ Existing notification added. Unread count: ${getUnreadCount()}');
  }

  void addNewNotification(NotificationModel notification) {
    _cachedNotifications.insert(0, notification);
    emit(NotificationLoaded(List<NotificationModel>.from(_cachedNotifications)));
    print('🔔 New notification added. Unread count: ${getUnreadCount()}');
  }

  void addNewNotificationFromFCM(RemoteMessage message) {
    final newNotification = NotificationModel.fromFCM(
      title: message.notification?.title ?? S.current.notificationsTitle,
      body: message.notification?.body ?? "",
      createdAt: DateTime.now(),
    );
    addNewNotification(newNotification);
  }

  void addTestNotification(String title, String body) {
    final testNotification = NotificationModel.fromFCM(
      title: title,
      body: body,
      createdAt: DateTime.now(),
    );
    addNewNotification(testNotification);
  }

  Future<void> loadNotifications() async {
    emit(NotificationLoading());
    try {
      _cachedNotifications = await _repository.fetchNotifications();
      emit(NotificationLoaded(List<NotificationModel>.from(_cachedNotifications)));
    } catch (e) {
      emit(NotificationError(e.toString()));
    }
  }

  int getUnreadCount() {
    return _cachedNotifications.where((n) => !n.isRead).length;
  }

  Future<int> fetchUnreadCount() async {
    return await _repository.fetchUnreadCount();
  }

  Future<void> markAllNotificationsAsRead(BuildContext context) async {
    emit(NotificationOperationLoading());
    try {
      final success = await _repository.markAllAsRead();
      if (success) {
        for (var i = 0; i < _cachedNotifications.length; i++) {
          _cachedNotifications[i].isRead = true;
        }
        final updatedList = List<NotificationModel>.from(_cachedNotifications);
        _cachedNotifications = updatedList;
        emit(NotificationLoaded(updatedList));
      } else {
        throw Exception('Failed to mark all as read');
      }
    } catch (e) {
      emit(NotificationError(e.toString()));
      print('❌ Error: $e');
    }
  }

  Future<void> deleteNotification(int id, BuildContext context) async {
    emit(NotificationOperationLoading());
    try {
      final success = await _repository.deleteNotification(id);
      if (success) {
        _cachedNotifications.removeWhere((notif) => notif.id == id);
        final updatedList = List<NotificationModel>.from(_cachedNotifications);
        _cachedNotifications = updatedList;
        emit(NotificationLoaded(updatedList));
      } else {
        throw Exception('Failed to delete notification');
      }
    } catch (e) {
      emit(NotificationError(e.toString()));
      print('❌ Error: $e');
    }
  }

  void refreshNotifications() {
    loadNotifications();
  }

  void refreshUnreadCountOnly() {
    if (state is NotificationLoaded) {
      emit(NotificationLoaded(List<NotificationModel>.from(_cachedNotifications)));
    }
  }

  void markNotificationAsRead(int notificationId) {
    final index = _cachedNotifications.indexWhere((n) => n.id == notificationId);
    if (index != -1 && !_cachedNotifications[index].isRead) {
      _cachedNotifications[index].isRead = true;
      emit(NotificationLoaded(List<NotificationModel>.from(_cachedNotifications)));
    }
  }
}

// ==================== CUSTOM DIALOG ====================
class CustomNotificationDialog extends StatelessWidget {
  final String message;
  final bool isSuccess;
  final bool isPending;
  final VoidCallback? onConfirm;

  const CustomNotificationDialog({
    super.key,
    required this.message,
    required this.isSuccess,
    this.isPending = false,
    this.onConfirm,
  });

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;

    return Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      child: Container(
        padding: EdgeInsets.all(screenWidth * 0.06),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: EdgeInsets.all(screenWidth * 0.06),
              decoration: BoxDecoration(
                color: isSuccess
                    ? Colors.green.withOpacity(0.1)
                    : isPending
                    ? Colors.orange.withOpacity(0.1)
                    : KprimaryColor.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Text(
                isSuccess ? '✓' : isPending ? '⏳' : '!',
                style: TextStyle(
                  fontSize: screenWidth * 0.1,
                  color: isSuccess
                      ? Colors.green
                      : isPending
                      ? Colors.orange
                      : KprimaryColor,
                ),
              ),
            ),
            SizedBox(height: screenWidth * 0.04),
            Text(
              isSuccess
                  ? S.of(context).successTitle
                  : isPending
                  ? S.of(context).pending
                  : S.of(context).attention,
              style: TextStyle(
                fontSize: screenWidth * 0.045,
                fontWeight: FontWeight.bold,
                color: isSuccess
                    ? Colors.green
                    : isPending
                    ? Colors.orange
                    : KprimaryColor,
              ),
            ),
            SizedBox(height: screenWidth * 0.03),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: screenWidth * 0.035,
                color: KprimaryText,
              ),
            ),
            SizedBox(height: screenWidth * 0.06),
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                if (onConfirm != null) {
                  onConfirm!();
                }
              },
              style: TextButton.styleFrom(
                foregroundColor: KprimaryColor,
                minimumSize: Size(screenWidth * 0.3, screenWidth * 0.1),
              ),
              child: Text(
                S.of(context).ok,
                style: TextStyle(
                  fontSize: screenWidth * 0.04,
                  color: KprimaryColor,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static Future<void> show({
    required BuildContext context,
    required String message,
    required bool isSuccess,
    bool isPending = false,
    VoidCallback? onConfirm,
  }) async {
    return showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return CustomNotificationDialog(
          message: message,
          isSuccess: isSuccess,
          isPending: isPending,
          onConfirm: onConfirm,
        );
      },
    );
  }
}

// ==================== DELETE CONFIRMATION DIALOG ====================
class DeleteConfirmationDialog extends StatelessWidget {
  final VoidCallback onDelete;

  const DeleteConfirmationDialog({
    super.key,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;

    return Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      child: Container(
        padding: EdgeInsets.all(screenWidth * 0.05),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: EdgeInsets.all(screenWidth * 0.05),
              decoration: BoxDecoration(
                color: Colors.red.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.delete_outline,
                size: screenWidth * 0.1,
                color: Colors.red,
              ),
            ),
            SizedBox(height: screenWidth * 0.04),
            Text(
              S.of(context).deleteConfirmation,
              style: TextStyle(
                fontSize: screenWidth * 0.045,
                fontWeight: FontWeight.bold,
                color: KprimaryText,
              ),
            ),
            SizedBox(height: screenWidth * 0.03),
            Text(
              S.of(context).deleteItemConfirmation,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: screenWidth * 0.035,
                color: SecoundText,
              ),
            ),
            SizedBox(height: screenWidth * 0.06),
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: () {
                      Navigator.of(context).pop();
                    },
                    style: TextButton.styleFrom(
                      foregroundColor: KprimaryColor,
                      padding: EdgeInsets.symmetric(vertical: screenWidth * 0.03),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: Text(
                      S.of(context).no,
                      style: TextStyle(
                        fontSize: screenWidth * 0.035,
                        color: KprimaryColor,
                      ),
                    ),
                  ),
                ),
                SizedBox(width: screenWidth * 0.03),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.of(context).pop();
                      onDelete();
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.red,
                      padding: EdgeInsets.symmetric(vertical: screenWidth * 0.03),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: Text(
                      S.of(context).delete,
                      style: TextStyle(
                        fontSize: screenWidth * 0.035,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static Future<void> show({
    required BuildContext context,
    required VoidCallback onDelete,
  }) async {
    return showDialog(
      context: context,
      barrierDismissible: true,
      builder: (BuildContext context) {
        return DeleteConfirmationDialog(
          onDelete: onDelete,
        );
      },
    );
  }
}

// ==================== NOTIFICATIONS PAGE ====================
class NotificationsPage extends StatelessWidget {
  const NotificationsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const _NotificationsPageContent();
  }
}

class _NotificationsPageContent extends StatefulWidget {
  const _NotificationsPageContent();

  @override
  State<_NotificationsPageContent> createState() => _NotificationsPageContentState();
}

class _NotificationsPageContentState extends State<_NotificationsPageContent> {
  bool _hasMarkedAllAsRead = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) {
        context.read<NotificationCubit>().refreshNotifications();
      }
    });
  }

  @override
  void dispose() {
    if (!_hasMarkedAllAsRead && mounted) {
      final cubit = context.read<NotificationCubit>();
      if (cubit.getUnreadCount() > 0) {
        cubit.markAllNotificationsAsRead(context);
        _hasMarkedAllAsRead = true;
      }
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final screenHeight = MediaQuery.of(context).size.height;

    return WillPopScope(
      onWillPop: () async {
        if (!_hasMarkedAllAsRead && mounted) {
          final cubit = context.read<NotificationCubit>();
          if (cubit.getUnreadCount() > 0) {
            await cubit.markAllNotificationsAsRead(context);
            _hasMarkedAllAsRead = true;
          }
        }
        Navigator.pop(context, true);
        return false;
      },
      child: Scaffold(
        backgroundColor: const Color(0xfffafafa),
        appBar: CustomAppBar(title: S.of(context).notificationsTitle),
        body: Directionality(
          textDirection: TextDirection.rtl,
          child: BlocConsumer<NotificationCubit, NotificationState>(
            listener: (context, state) {
              if (state is NotificationError) {
                print('❌ Error: ${state.message}');
              }
              if (state is NotificationOperationSuccess) {
                print('✅ ${state.message}');
              }
            },
            builder: (context, state) {
              if (state is NotificationLoading || state is NotificationOperationLoading) {
                return _buildShimmerLoading(screenWidth, screenHeight);
              } else if (state is NotificationLoaded) {
                final notifications = state.notifications;
                if (notifications.isEmpty) {
                  return _buildEmptyState(
                    S.of(context).noNotifications,
                    screenWidth,
                    screenHeight,
                    isError: false,
                  );
                }
                return RefreshIndicator(
                  onRefresh: () async {
                    context.read<NotificationCubit>().refreshNotifications();
                  },
                  child: ListView.builder(
                    padding: EdgeInsets.all(screenWidth * 0.04),
                    itemCount: notifications.length,
                    itemBuilder: (context, index) {
                      final item = notifications[index];
                      return _buildNotificationItem(
                        context,
                        item,
                        screenWidth,
                        screenHeight,
                      );
                    },
                  ),
                );
              } else if (state is NotificationError) {
                return _buildEmptyState(
                  state.message,
                  screenWidth,
                  screenHeight,
                  isError: true,
                  onRetry: () => context.read<NotificationCubit>().refreshNotifications(),
                );
              }
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );
  }

  void _showDeleteSingleDialog(BuildContext context, int id) {
    DeleteConfirmationDialog.show(
      context: context,
      onDelete: () {
        context.read<NotificationCubit>().deleteNotification(id, context);
      },
    );
  }

  Widget _buildNotificationItem(
      BuildContext context,
      NotificationModel item,
      double screenWidth,
      double screenHeight,
      ) {
    return Container(
      margin: EdgeInsets.symmetric(vertical: screenHeight * 0.01),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(screenWidth * 0.03),
        border: Border.all(
          color: KprimaryColor.withOpacity(0.3),
          width: 1.5,
        ),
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
        child: Slidable(
          key: ValueKey(item.id),
          endActionPane: ActionPane(
            motion: const DrawerMotion(),
            extentRatio: 0.25,
            children: [
              SlidableAction(
                onPressed: (_) async {
                  _showDeleteSingleDialog(context, item.id);
                },
                backgroundColor: const Color(0xffDD0C0C),
                foregroundColor: Colors.white,
                icon: Icons.delete,
                label: S.of(context).delete,
                padding: EdgeInsets.zero,
              ),
            ],
          ),
          child: Container(
            padding: EdgeInsets.all(screenWidth * 0.04),
            decoration: BoxDecoration(
              color: item.isRead
                  ? Colors.white
                  : KprimaryColor.withOpacity(0.1),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: screenWidth * 0.12,
                  height: screenWidth * 0.12,
                  decoration: BoxDecoration(
                    color: KprimaryColor.withOpacity(0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: Icon(
                      item.isRead ? Icons.notifications_none : Icons.notifications_active,
                      color: KprimaryColor,
                      size: screenWidth * 0.06,
                    ),
                  ),
                ),
                SizedBox(width: screenWidth * 0.03),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: screenWidth * 0.035,
                          color: KprimaryText,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      SizedBox(height: screenHeight * 0.005),
                      Text(
                        item.body,
                        style: TextStyle(
                          fontSize: screenWidth * 0.03,
                          color: SecoundText,
                          fontWeight: FontWeight.w500,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (item.orderNumber != null) ...[
                        SizedBox(height: screenHeight * 0.005),
                        Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: screenWidth * 0.02,
                            vertical: screenHeight * 0.003,
                          ),
                          decoration: BoxDecoration(
                            color: KprimaryColor.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            '${S.of(context).orderNumberLabel}: ${item.orderNumber}',
                            style: TextStyle(
                              fontSize: screenWidth * 0.025,
                              color: KprimaryColor,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                      SizedBox(height: screenHeight * 0.005),
                      Text(
                        item.formattedDateTime,
                        style: TextStyle(
                          fontSize: screenWidth * 0.02,
                          color: SecoundText,
                        ),
                      ),
                    ],
                  ),
                ),
                if (!item.isRead)
                  Container(
                    width: screenWidth * 0.025,
                    height: screenWidth * 0.025,
                    decoration: const BoxDecoration(
                      color: Color(0xffFF580E),
                      shape: BoxShape.circle,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildShimmerLoading(double screenWidth, double screenHeight) {
    return ListView.separated(
      padding: EdgeInsets.all(screenWidth * 0.04),
      itemCount: 4,
      separatorBuilder: (_, __) => SizedBox(height: screenHeight * 0.015),
      itemBuilder: (_, __) => Shimmer.fromColors(
        baseColor: Colors.grey[300]!,
        highlightColor: Colors.grey[100]!,
        child: Container(
          height: screenHeight * 0.12,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(screenWidth * 0.03),
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState(
      String message,
      double screenWidth,
      double screenHeight, {
        bool isError = false,
        VoidCallback? onRetry,
      }) {
    return Center(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: screenWidth * 0.04),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (!isError)
              Container(
                width: screenWidth * 0.5,
                height: screenWidth * 0.5,
                decoration: const BoxDecoration(
                  image: DecorationImage(
                    image: AssetImage('Assets/empty 1.png'),
                    fit: BoxFit.contain,
                  ),
                ),
              ),
            if (isError)
              Icon(
                Icons.error_outline,
                size: screenWidth * 0.15,
                color: Colors.red.shade300,
              ),
            SizedBox(height: screenHeight * 0.03),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: screenWidth * 0.035,
                fontWeight: FontWeight.bold,
                color: isError ? Colors.red.shade700 : KprimaryText,
              ),
            ),
            if (!isError) ...[
              SizedBox(height: screenHeight * 0.01),
              Text(
                S.of(context).exclusiveOffer,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: screenWidth * 0.03,
                  color: Colors.grey[700],
                ),
              ),
            ],
            SizedBox(height: screenHeight * 0.02),
            if (!isError)
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.pushReplacement(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const HomeStructure(),
                      ),
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: KprimaryColor,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(4),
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
            if (isError && onRetry != null)
              ElevatedButton(
                onPressed: onRetry,
                style: ElevatedButton.styleFrom(
                  backgroundColor: KprimaryColor,
                  padding: EdgeInsets.symmetric(
                    horizontal: screenWidth * 0.08,
                    vertical: screenHeight * 0.015,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child: Text(
                  S.of(context).tryAgain,
                  style: TextStyle(
                    color: SecoundColor,
                    fontSize: screenWidth * 0.035,
                  ),
                ),
              ),
            SizedBox(height: screenHeight * 0.1),
          ],
        ),
      ),
    );
  }
}