import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:tawqalnajah/Feature/Buyer/Home/presentation/view_model/views/widgets/suggestions.dart';
import 'package:tawqalnajah/Feature/Buyer/Home/presentation/view_model/views/widgets/tawqalOffers.dart';
import 'package:tawqalnajah/Feature/Buyer/Home/presentation/view_model/views/widgets/HomeHeader.dart';
import '../../../../../../../Core/utiles/Colors.dart';
import '../../../../../../../generated/l10n.dart';
import '../../../../../Auth/presentation/login.dart';
import '../../../../../Buyer/Notification/presentation/view_model/views/Notification.dart';
import '../../../../Categories/presentation/view_model/views/Widgets/CategoryList.dart';
import '../../../../Categories/presentation/view_model/views/CategoryPage.dart';
import '../../../../Product/Data/Models/ProductModel.dart';
import '../../../Data/repo/BannerRepository.dart';
import '../bannar_cubit.dart';
import '../home_state.dart';
import 'HomeStructure.dart';
import 'widgets/BannerSection.dart';
import 'package:tawqalnajah/Feature/Buyer/Home/Data/Model/CategoryModel.dart';
import 'package:tawqalnajah/Feature/Buyer/Home/presentation/view_model/home_cubit.dart';
import '../../../../Categories/presentation/view_model/views/Widgets/CategoriesHeader.dart';

class _HeaderData {
  final bool isLoading;
  final String name;
  final String image;
  const _HeaderData(this.isLoading, this.name, this.image);
}

class _CategoryData {
  final List<CategoryModel> categories;
  final bool hasError;
  const _CategoryData(this.categories, this.hasError);
}

class BuyerHomePage extends StatefulWidget {
  const BuyerHomePage({super.key});

  @override
  State<BuyerHomePage> createState() => _BuyerHomePageState();
}

class _BuyerHomePageState extends State<BuyerHomePage> with WidgetsBindingObserver {
  static const List<IconData> icons = [
    Icons.storefront,
    Icons.smartphone_sharp,
    Icons.dry_cleaning_outlined,
    Icons.table_restaurant_outlined,
    Icons.sports_volleyball_outlined,
    Icons.kitchen_outlined,
    Icons.health_and_safety_outlined,
    Icons.book_outlined,
  ];

  late final BannerCubit _bannerCubit;
  late final HomeCubit _homeCubit;

  bool _authExpired = false;
  bool _networkHasError = false;

  // ✅ متغير لتتبع الـ NotificationCubit
  NotificationCubit? _notificationCubit;

  // ✅ StreamSubscription لتحديث الصفحة
  StreamSubscription? _notificationSubscription;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _bannerCubit = BannerCubit(repo: BannerRepository());
    _homeCubit = HomeCubit();
    _loadTokenAndBanners();
    _homeCubit.loadProfile();
    _homeCubit.loadCategories();

    // ✅ الاستماع لتغييرات الـ NotificationCubit لتحديث الصفحة
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _setupNotificationListener();
    });
  }

  // ✅ إعداد مستمع للإشعارات لتحديث الـ UI
  void _setupNotificationListener() {
    try {
      _notificationCubit = context.read<NotificationCubit>();
      if (_notificationCubit != null) {
        _notificationSubscription = _notificationCubit!.stream.listen((state) {
          if (mounted) {
            print('🔔 Notification state changed, rebuilding UI...');
            // ✅ إعادة بناء الصفحة عند تغيير حالة الإشعارات
            setState(() {});
          }
        });
      }
    } catch (e) {
      print('❌ Error setting up notification listener: $e');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // ✅ لما التطبيق يرجع من الخلفية
    if (state == AppLifecycleState.resumed) {
      _refreshNotifications();
    }
  }

  void _refreshNotifications() {
    Future.delayed(Duration.zero, () {
      if (mounted) {
        try {
          // ✅ تحديث الإشعارات من الـ API
          final cubit = context.read<NotificationCubit>();
          cubit.refreshNotifications();
          // ✅ إعادة بناء الصفحة بعد التحديث
          setState(() {});
          print('🔄 Notifications refreshed from API');
        } catch (e) {
          print('❌ Error refreshing notifications: $e');
        }
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // ✅ تحديث الإشعارات كل مرة تظهر فيها الصفحة
    _refreshNotifications();
    // ✅ إعادة إعداد المستمع إذا لزم الأمر
    _setupNotificationListener();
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
      print('Error loading token: $e');
      _bannerCubit.loadBanners();
    }
  }

  @override
  void dispose() {
    // ✅ إلغاء الاشتراك لتجنب تسريب الذاكرة
    _notificationSubscription?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _bannerCubit.close();
    _homeCubit.close();
    super.dispose();
  }

  Future<void> _onRefresh() async {
    _authExpired = false;
    _networkHasError = false;

    _bannerCubit.loadBanners();
    await _homeCubit.loadProfile();
    await _homeCubit.loadCategories();

    if (mounted) {
      await context.read<NotificationCubit>().loadNotifications();
      // ✅ إعادة بناء الصفحة بعد التحديث
      setState(() {});
    }

    await Future.delayed(const Duration(seconds: 1));
  }

  void _navigateToCategoryPage(BuildContext context, CategoryModel category,
      {String? displayLabel}) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CategoryPage(
          apiName: category.name,
          displayName: displayLabel ?? category.name,
          categoryId: category.id,
        ),
      ),
    ).then((_) {
      // ✅ بعد العودة من الصفحة، تحديث الإشعارات
      _refreshNotifications();
    });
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

  bool _hasNetworkError(bool categoriesError) {
    return categoriesError || _networkHasError;
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final screenWidth = size.width;
    final screenHeight = size.height;

    final List<String> labels = [
      S.of(context).marketplace,
      S.of(context).electronics,
      S.of(context).fashion,
      S.of(context).furniture,
      S.of(context).toys,
      S.of(context).kitchen,
      S.of(context).health,
      S.of(context).books,
    ];
    final cardHeight = screenHeight * 0.35;
    final cardWidth = cardHeight * 0.65;

    return MultiBlocProvider(
      providers: [
        BlocProvider<BannerCubit>.value(value: _bannerCubit),
        BlocProvider<HomeCubit>.value(value: _homeCubit),
      ],
      child: BlocConsumer<BannerCubit, BannerState>(
        listener: (context, bannerState) {
          if (bannerState is BannerError) {
            final msg = bannerState.message?.toLowerCase() ?? "";

            if (msg.contains("401") || msg.contains("unauthorized")) {
              _authExpired = true;
            } else {
              _networkHasError = true;
            }
          } else if (bannerState is BannerLoaded || bannerState is BannerLoading) {
            _authExpired = false;
            _networkHasError = false;
          }
        },
        builder: (context, bannerState) {
          List<String> banners = [];
          List<ProductModel> tawqalProducts = [];
          List<ProductModel> suggestedProducts = [];

          if (bannerState is BannerLoaded) {
            banners = bannerState.banners;
            tawqalProducts = bannerState.tawqalProducts;
            suggestedProducts = bannerState.suggestedProducts;
          }
          final isBannerLoading = bannerState is BannerLoading && banners.isEmpty;
          final hasBannerError = bannerState is BannerError && !_authExpired;

          if (_authExpired) {
            return Scaffold(
              backgroundColor: Colors.white,
              body: _buildAuthExpiredWidget(screenWidth, screenHeight),
            );
          }

          return Scaffold(
            backgroundColor: Colors.grey[100],
            body: AnnotatedRegion<SystemUiOverlayStyle>(
              value: const SystemUiOverlayStyle(
                statusBarColor: Colors.white,
                statusBarIconBrightness: Brightness.dark,
              ),
              child: RefreshIndicator(
                color: KprimaryColor,
                onRefresh: _onRefresh,
                child: CustomScrollView(
                  physics: const BouncingScrollPhysics(),
                  slivers: [
                    SliverPadding(
                      padding: EdgeInsets.only(top: screenWidth * 0.06),
                      sliver: SliverToBoxAdapter(
                        child: BlocSelector<HomeCubit, HomeState, _HeaderData>(
                          selector: (state) => _HeaderData(
                            state.isProfileLoading,
                            state.userName,
                            state.userImage,
                          ),
                          builder: (context, data) {
                            return HomeHeader(
                              isLoading: data.isLoading,
                              userName: data.name,
                              userImage: data.image,
                              screenWidth: screenWidth,
                              onNotificationPressed: () async {
                                await Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => const NotificationsPage(),
                                  ),
                                );
                                // ✅ بعد العودة من صفحة الإشعارات، تحديث الـ Badge
                                _refreshNotifications();
                              },
                              onProfileTap: null,
                            );
                          },
                        ),
                      ),
                    ),
                    SliverPadding(
                      padding: EdgeInsets.symmetric(
                        horizontal: screenWidth * 0.04,
                        vertical: screenHeight * 0.02,
                      ),
                      sliver: SliverToBoxAdapter(
                        child: SearchFilterBar(
                          screenWidth: screenWidth,
                          onSearchTap: () =>
                              context.read<BottomNavBCubit>().setIndex(1),
                        ),
                      ),
                    ),
                    SliverPadding(
                      padding: EdgeInsets.symmetric(horizontal: screenWidth * 0.04),
                      sliver: SliverToBoxAdapter(
                        child: BlocSelector<HomeCubit, HomeState, bool>(
                          selector: (state) => state.categoriesHasError,
                          builder: (context, categoriesHasError) {
                            return CategoriesHeader(
                              screenWidth: screenWidth,
                              title: S.of(context).categories,
                              showRefresh: categoriesHasError,
                              onRefresh: () =>
                                  context.read<HomeCubit>().loadCategories(),
                            );
                          },
                        ),
                      ),
                    ),
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(
                        screenWidth * 0.04,
                        screenHeight * 0.015,
                        screenWidth * 0.04,
                        0,
                      ),
                      sliver: SliverToBoxAdapter(
                        child: BlocSelector<HomeCubit, HomeState, _CategoryData>(
                          selector: (state) => _CategoryData(
                            state.categories,
                            state.categoriesHasError,
                          ),
                          builder: (context, data) {
                            if (_hasNetworkError(data.hasError) || hasBannerError) {
                              return _buildNetworkErrorWidget(
                                  context, screenWidth, screenHeight);
                            }

                            return CategoryList(
                              categories: data.categories,
                              icons: icons,
                              labels: labels,
                              width: screenWidth,
                              onCategoryTap: (category, displayLabelLocal) {
                                _navigateToCategoryPage(context, category,
                                    displayLabel: displayLabelLocal);
                              },
                            );
                          },
                        ),
                      ),
                    ),
                    SliverPadding(
                      padding: EdgeInsets.all(screenWidth * 0.04),
                      sliver: SliverToBoxAdapter(
                        child: BannerSection(
                          screenWidth: screenWidth,
                          screenHeight: screenHeight,
                          banners: banners,
                          isLoading: isBannerLoading,
                          hasError: hasBannerError,
                        ),
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: TawqalOffersSection(
                        screenWidth: screenWidth,
                        screenHeight: screenHeight,
                        cardWidth: cardWidth,
                        cardHeight: cardHeight,
                        isLoading: isBannerLoading,
                        tawqalProducts: tawqalProducts,
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: SuggestionsSection(
                        screenWidth: screenWidth,
                        screenHeight: screenHeight,
                        cardWidth: cardWidth,
                        cardHeight: cardHeight,
                        isLoading: isBannerLoading,
                        suggestedProducts: suggestedProducts,
                      ),
                    ),
                    SliverPadding(
                      padding: EdgeInsets.only(bottom: screenHeight * 0.02),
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
              style: TextStyle(color: Colors.white),
            ),
          )
        ],
      ),
    );
  }

  Widget _buildNetworkErrorWidget(
      BuildContext context, double screenWidth, double screenHeight) {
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
}

class SearchFilterBar extends StatelessWidget {
  final double screenWidth;
  final VoidCallback onSearchTap;

  const SearchFilterBar({
    Key? key,
    required this.screenWidth,
    required this.onSearchTap,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          flex: 4,
          child: GestureDetector(
            onTap: onSearchTap,
            child: SizedBox(
              height: screenWidth * 0.12,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: const Color(0xffE9E9E9),
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Color.fromRGBO(128, 128, 128, 0.2),
                      blurRadius: 5,
                      offset: Offset(0, 3),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    SizedBox(width: screenWidth * 0.035),
                    Icon(
                      Icons.search,
                      color: Colors.grey,
                      size: screenWidth * 0.06,
                    ),
                    SizedBox(width: screenWidth * 0.035),
                    Expanded(
                      child: TextField(
                        enabled: false,
                        style: TextStyle(
                          fontSize: screenWidth * 0.03,
                          color: Colors.black87,
                          fontWeight: FontWeight.bold,
                        ),
                        decoration: InputDecoration(
                          hintText: S.of(context).search,
                          hintStyle: TextStyle(
                            fontSize: screenWidth * 0.03,
                            fontWeight: FontWeight.bold,
                            color: Colors.grey.shade600,
                          ),
                          border: InputBorder.none,
                          contentPadding: EdgeInsets.symmetric(
                            vertical: screenWidth * 0.035,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        SizedBox(width: screenWidth * 0.02),
        GestureDetector(
          onTap: () => context.read<BottomNavBCubit>().setIndex(1),
          child: Container(
            height: screenWidth * 0.12,
            width: screenWidth * 0.12,
            decoration: BoxDecoration(
              color: KprimaryColor,
              borderRadius: BorderRadius.circular(8),
              boxShadow: const [
                BoxShadow(
                  color: Color.fromRGBO(128, 128, 128, 0.2),
                  blurRadius: 5,
                  offset: Offset(0, 3),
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
    );
  }
}