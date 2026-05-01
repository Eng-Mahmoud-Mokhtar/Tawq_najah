import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:tawqalnajah/Core/utiles/Colors.dart';
import 'package:tawqalnajah/Feature/Seller/Home/presentation/view_model/views/widgets/RelatedSeaction.dart';
import 'package:tawqalnajah/generated/l10n.dart';
import 'package:tawqalnajah/Feature/Buyer/Home/presentation/view_model/views/widgets/HomeHeader.dart';
import 'package:tawqalnajah/Feature/Buyer/Home/presentation/view_model/home_cubit.dart';
import 'package:tawqalnajah/Feature/Buyer/Home/presentation/view_model/home_state.dart';
import 'package:tawqalnajah/Feature/Seller/Notification/presentation/view_model/views/Notification.dart';
import '../../../../../Auth/presentation/login.dart';
import '../../../../../Buyer/Home/Data/repo/BannerRepository.dart';
import '../../../../../Buyer/Home/presentation/view_model/bannar_cubit.dart';
import '../../../../../Buyer/Home/presentation/view_model/views/widgets/BannerSection.dart';
import '../../../../../Buyer/Product/Data/Models/ProductModel.dart';
import '../../../../Orders/presentation/view_model/views/SellerNewOrdersPage.dart';
import '../../../../Orders/presentation/view_model/views/FinancialAccountsPage.dart';
import '../../../../Orders/presentation/view_model/views/SellerActiveOrdersPage.dart';
import '../../../../Orders/presentation/view_model/views/SellerCancelledOrdersPage.dart';

// ✅ Model صغير للـ Header
class _HeaderData {
  final bool isLoading;
  final String name;
  final String image;

  const _HeaderData(this.isLoading, this.name, this.image);
}

class SallerHomePage extends StatefulWidget {
  const SallerHomePage({super.key});

  @override
  State<SallerHomePage> createState() => _SallerHomePageState();
}

class _SallerHomePageState extends State<SallerHomePage> {
  late final BannerCubit _bannerCubit;
  late final HomeCubit _homeCubit;

  bool _authExpired = false;
  bool _networkHasError = false;

  @override
  void initState() {
    super.initState();
    _bannerCubit = BannerCubit(repo: BannerRepository());
    _homeCubit = HomeCubit();
    _loadTokenAndBanners();
    _homeCubit.loadProfile();
  }

  Future<void> _loadTokenAndBanners() async {
    const storage = FlutterSecureStorage();
    try {
      final token = await storage.read(key: 'user_token');
      if (token != null) {
        _bannerCubit.repo.token = token;
      }
      _bannerCubit.loadBanners();
    } catch (e) {
      _bannerCubit.loadBanners();
    }
  }

  @override
  void dispose() {
    _bannerCubit.close();
    _homeCubit.close();
    super.dispose();
  }

  Future<void> _onRefresh() async {
    _authExpired = false;
    _networkHasError = false;

    _bannerCubit.loadBanners();
    await _homeCubit.loadProfile();
    await Future.delayed(const Duration(seconds: 1));
  }

  Future<void> _handleSessionExpired() async {
    const storage = FlutterSecureStorage();
    await storage.delete(key: "user_token");

    if (!mounted) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;

      try {
        Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
          MaterialPageRoute(
            builder: (context) => const LoginScreen(),
          ),
              (route) => false,
        );
      } catch (e) {
        print('Navigation error: $e');
        try {
          if (!mounted) return;
          Navigator.of(context).popUntil((route) => route.isFirst);
          Navigator.of(context).pushReplacement(
            MaterialPageRoute(
              builder: (context) => const LoginScreen(),
            ),
          );
        } catch (e2) {
          print('Second navigation attempt failed: $e2');
        }
      }
    });
  }

  Widget _buildAuthExpiredWidget(double screenWidth, double screenHeight) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.lock_outline,
            color: Colors.red,
            size: screenWidth * 0.15,
          ),
          SizedBox(height: screenHeight * 0.02),
          Text(
            S.of(context).sessionExpiredTitle,
            style: TextStyle(
              fontSize: screenWidth * 0.045,
              fontWeight: FontWeight.bold,
            ),
          ),
          SizedBox(height: screenHeight * 0.01),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: screenWidth * 0.08),
            child: Text(
              S.of(context).sessionExpiredMessage,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: screenWidth * 0.035,
                color: Colors.grey,
              ),
            ),
          ),
          SizedBox(height: screenHeight * 0.03),
          ElevatedButton(
            onPressed: _handleSessionExpired,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xffFF580E),
              padding: EdgeInsets.symmetric(
                horizontal: screenWidth * 0.08,
                vertical: screenHeight * 0.015,
              ),
            ),
            child: Text(
              S.of(context).loginAgain,
              style: const TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNetworkErrorWidget(
      BuildContext context,
      double screenWidth,
      double screenHeight,
      ) {
    return Center(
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
            padding: EdgeInsets.symmetric(horizontal: screenWidth * 0.03),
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
            onPressed: () async {
              _networkHasError = false;
              await _onRefresh();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xffFF580E),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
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
    );
  }

  Widget buildServiceItem({
    required IconData icon,
    required String title,
    required double screenWidth,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: (screenWidth - (screenWidth * 0.12)) / 2,
        height: screenWidth * 0.3,
        decoration: BoxDecoration(
          color: KprimaryColor.withOpacity(0.1),
          borderRadius: BorderRadius.circular(screenWidth * 0.03),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: KprimaryColor, size: screenWidth * 0.07),
            SizedBox(height: screenWidth * 0.03),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: KprimaryText,
                fontSize: screenWidth * 0.03,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // ✅ استخدام MediaQuery.sizeOf مرة واحدة
    final size = MediaQuery.sizeOf(context);
    final screenWidth = size.width;
    final screenHeight = size.height;
    final cardHeight = screenHeight * 0.35;
    final cardWidth = cardHeight * 0.65;

    return MultiBlocProvider(
      providers: [
        BlocProvider<BannerCubit>.value(value: _bannerCubit),
        BlocProvider<HomeCubit>.value(value: _homeCubit),
      ],
      child: BlocConsumer<BannerCubit, BannerState>(
        // ✅ listener مبسط - بدون setState
        listener: (context, state) {
          if (state is BannerError) {
            final msg = state.message?.toLowerCase() ?? "";

            if (msg.contains("401") || msg.contains("unauthorized")) {
              _authExpired = true;
            } else {
              _networkHasError = true;
            }
          } else if (state is BannerLoaded || state is BannerLoading) {
            _authExpired = false;
            _networkHasError = false;
          }
        },
        builder: (context, bannerState) {
          // ✅ استخراج البيانات مباشرة من الـ state
          final banners = bannerState is BannerLoaded ? bannerState.banners : <String>[];
          final suggestedProducts = bannerState is BannerLoaded ? bannerState.suggestedProducts : <ProductModel>[];
          final isBannerLoading = bannerState is BannerLoading;
          final hasBannerError = bannerState is BannerError && !_authExpired;

          if (_authExpired) {
            return Scaffold(
              backgroundColor: Colors.white,
              body: _buildAuthExpiredWidget(screenWidth, screenHeight),
            );
          }

          if (hasBannerError || _networkHasError) {
            return Scaffold(
              backgroundColor: Colors.grey[100],
              body: _buildNetworkErrorWidget(
                context,
                screenWidth,
                screenHeight,
              ),
            );
          }

          return AnnotatedRegion<SystemUiOverlayStyle>(
            value: const SystemUiOverlayStyle(
              statusBarColor: Colors.white,
              statusBarIconBrightness: Brightness.dark,
            ),
            child: Scaffold(
              backgroundColor: Colors.grey[100],
              body: RefreshIndicator(
                color: KprimaryColor,
                onRefresh: _onRefresh,
                // ✅ استخدام CustomScrollView بدلاً من SingleChildScrollView
                child: CustomScrollView(
                  physics: const AlwaysScrollableScrollPhysics(
                    parent: BouncingScrollPhysics(),
                  ),
                  slivers: [
                    // Header - Selector واحد يجمع كل البيانات
                    SliverPadding(
                      padding: EdgeInsets.only(top: screenHeight * 0.04),
                      sliver: SliverToBoxAdapter(
                        child: BlocSelector<HomeCubit, HomeState, _HeaderData>(
                          selector: (homeState) => _HeaderData(
                            homeState.isProfileLoading,
                            homeState.userName,
                            homeState.userImage,
                          ),
                          builder: (context, data) {
                            return HomeHeader(
                              isLoading: data.isLoading,
                              userName: data.name,
                              userImage: data.image,
                              screenWidth: screenWidth,
                              onNotificationPressed: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => const NotificationsPage(),
                                  ),
                                );
                              },
                              onProfileTap: null,
                            );
                          },
                        ),
                      ),
                    ),

                    // المحتوى الرئيسي
                    SliverPadding(
                      padding: EdgeInsets.symmetric(
                        horizontal: screenWidth * 0.04,
                      ),
                      sliver: SliverList(
                        delegate: SliverChildListDelegate([
                          SizedBox(height: screenHeight * 0.02),

                          // Banner Section
                          BannerSection(
                            screenWidth: screenWidth,
                            screenHeight: screenHeight,
                            banners: banners,
                            isLoading: isBannerLoading,
                            hasError: hasBannerError,
                          ),

                          SizedBox(height: screenHeight * 0.02),

                          // Our Services Title
                          Text(
                            S.of(context).ourServices,
                            style: TextStyle(
                              fontSize: screenWidth * 0.035,
                              fontWeight: FontWeight.bold,
                              color: KprimaryText,
                            ),
                          ),

                          SizedBox(height: screenHeight * 0.015),

                          // Service Items Grid
                          Wrap(
                            spacing: screenWidth * 0.04,
                            runSpacing: screenWidth * 0.04,
                            alignment: WrapAlignment.center,
                            children: [
                              buildServiceItem(
                                icon: Icons.shopping_cart_outlined,
                                title: S.of(context).newOrders,
                                screenWidth: screenWidth,
                                onTap: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) =>
                                      const SellerNewOrdersPage(),
                                    ),
                                  );
                                },
                              ),
                              buildServiceItem(
                                icon: Icons.inventory_2_outlined,
                                title: S.of(context).manageOrders,
                                screenWidth: screenWidth,
                                onTap: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) =>
                                      const SellerActiveOrdersPage(),
                                    ),
                                  );
                                },
                              ),
                              buildServiceItem(
                                icon: Icons.cancel_outlined,
                                title: S.of(context).cancelledOrders,
                                screenWidth: screenWidth,
                                onTap: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) =>
                                      const SellerCancelledOrdersPage(),
                                    ),
                                  );
                                },
                              ),
                              buildServiceItem(
                                icon: Icons.receipt_long_outlined,
                                title: S.of(context).FinancialAccounts,
                                screenWidth: screenWidth,
                                onTap: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) =>
                                      const FinancialAccountsPage(),
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),

                          SizedBox(height: screenHeight * 0.01),

                          // Related Section
                          RelatedSection(
                            screenWidth: screenWidth,
                            screenHeight: screenHeight,
                            cardWidth: cardWidth,
                            cardHeight: cardHeight,
                            isLoading: isBannerLoading,
                            suggestedProducts: suggestedProducts,
                          ),

                          SizedBox(height: screenHeight * 0.02),
                        ]),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}