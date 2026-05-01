import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:tawqalnajah/Feature/Buyer/Home/presentation/view_model/views/widgets/ShimmerContainer.dart';
import '../../../../../../../generated/l10n.dart';
import '../../../../../Notification/presentation/view_model/views/Notification.dart';
import 'ImageHome.dart';
import 'package:tawqalnajah/Core/utiles/Colors.dart';

class HomeHeader extends StatelessWidget {
  final bool isLoading;
  final String userName;
  final String userImage;
  final double screenWidth;
  final VoidCallback onNotificationPressed;
  final VoidCallback? onProfileTap;

  const HomeHeader({
    super.key,
    required this.isLoading,
    required this.userName,
    required this.userImage,
    required this.screenWidth,
    required this.onNotificationPressed,
    this.onProfileTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: screenWidth * 0.04),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // ================= USER INFO =================
          Row(
            children: [
              isLoading
                  ? ShimmerContainer(
                height: screenWidth * 0.13,
                width: screenWidth * 0.13,
                radius: screenWidth * 0.13,
              )
                  : GestureDetector(
                onTap: onProfileTap,
                child: ClipOval(
                  child: Container(
                    width: screenWidth * 0.13,
                    height: screenWidth * 0.13,
                    color: Colors.white,
                    child: userImage.isEmpty ||
                        userImage ==
                            ImageHome.getValidImageUrl(null)
                        ? Icon(
                      Icons.person,
                      color: KprimaryText,
                      size: screenWidth * 0.06,
                    )
                        : CachedNetworkImage(
                      imageUrl: userImage,
                      fit: BoxFit.cover,
                      placeholder: (context, url) => Center(
                        child: SizedBox(
                          width: screenWidth * 0.04,
                          height: screenWidth * 0.04,
                          child: const CircularProgressIndicator(
                            strokeWidth: 2,
                          ),
                        ),
                      ),
                      errorWidget: (context, url, error) => Icon(
                        Icons.person,
                        color: KprimaryText,
                        size: screenWidth * 0.06,
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(width: screenWidth * 0.03),

              // ================= NAME =================
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  isLoading
                      ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ShimmerContainer(
                        height: screenWidth * 0.035,
                        width: screenWidth * 0.35,
                        radius: 6,
                      ),
                      SizedBox(height: screenWidth * 0.015),
                      ShimmerContainer(
                        height: screenWidth * 0.028,
                        width: screenWidth * 0.25,
                        radius: 6,
                      ),
                    ],
                  )
                      : SizedBox(
                    width: screenWidth * 0.45,
                    child: Text(
                      userName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: screenWidth * 0.04,
                        fontWeight: FontWeight.bold,
                        color: Colors.black87,
                      ),
                    ),
                  ),
                  if (!isLoading)
                    Text(
                      S.of(context).happyShopping,
                      style: TextStyle(
                        fontSize: screenWidth * 0.03,
                        color: Colors.grey[700],
                      ),
                    ),
                ],
              ),
            ],
          ),

          // ================= NOTIFICATION ICON WITH BADGE =================
          // ✅ BlocBuilder مع buildWhen محسن للتحديث الفوري
          BlocBuilder<NotificationCubit, NotificationState>(
            buildWhen: (previous, current) {
              // ✅ يتحدث عند أي تغيير في الـ state
              // هذا يضمن تحديث الـ Badge فوراً عند وصول إشعار جديد
              return current is NotificationLoaded ||
                  current is NotificationOperationLoading ||
                  current is NotificationOperationSuccess;
            },
            builder: (context, state) {
              int unreadCount = 0;

              if (state is NotificationLoaded) {
                unreadCount = state.notifications.where((n) => !n.isRead).length;
              } else {
                try {
                  final cubit = context.read<NotificationCubit>();
                  unreadCount = cubit.getUnreadCount();
                } catch (e) {
                  unreadCount = 0;
                }
              }

              print('🔔 HomeHeader - Unread count: $unreadCount');

              return Stack(
                clipBehavior: Clip.none,
                children: [
                  IconButton(
                    icon: Icon(
                      Icons.notifications_none,
                      color: KprimaryColor,
                      size: screenWidth * 0.07,
                    ),
                    onPressed: onNotificationPressed,
                  ),

                  // 🔴 BADGE - يظهر فقط إذا فيه إشعارات غير مقروءة
                  if (unreadCount > 0 && !isLoading)
                    Positioned(
                      top: 2,
                      right: 2,
                      child: Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: screenWidth * 0.01,
                          vertical: screenWidth * 0.005,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xffFF580E),
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xffFF580E).withOpacity(0.6),
                              blurRadius: 4,
                              spreadRadius: 1,
                            ),
                          ],
                        ),
                        constraints: BoxConstraints(
                          minWidth: screenWidth * 0.045,
                          minHeight: screenWidth * 0.045,
                        ),
                        child: Center(
                          child: Text(
                            unreadCount > 99 ? '99+' : '$unreadCount',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: screenWidth * 0.025,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}