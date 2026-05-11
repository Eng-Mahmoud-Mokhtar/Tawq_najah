import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../../../../../../Core/Services/api_constants.dart';
import '../../../../../../Core/Widgets/AppBar.dart';
import '../../../../../../generated/l10n.dart';
import '../MonthlyOrderCount.dart';
import '../MonthlyProfit.dart';
import '../OrderReport.dart';
import 'ProfitDetailsPage.dart';

class FinancialAccountsPage extends StatefulWidget {
  const FinancialAccountsPage({super.key});

  @override
  State<FinancialAccountsPage> createState() => _FinancialAccountsPageState();
}

class _FinancialAccountsPageState extends State<FinancialAccountsPage> {
  final Dio _dio = Dio();
  final FlutterSecureStorage _storage = const FlutterSecureStorage();

  List<OrderReport> allOrders = [];
  List<MonthlyOrderCount> monthlyOrderCounts = [];
  List<MonthlyProfit> monthlyProfits = [];
  int totalOrders = 0;
  double totalRevenue = 0;
  bool _isLoading = true;
  bool _hasError = false;
  String _errorMessage = '';

  @override
  void initState() {
    super.initState();
    _fetchFinancialAccounts();
  }

  Future<String?> _getToken() async {
    try {
      String? token = await _storage.read(key: 'user_token');
      if (token == null || token.isEmpty) {
        token = await _storage.read(key: 'token');
      }
      if (token == null || token.isEmpty) {
        token = await _storage.read(key: 'access_token');
      }
      return token;
    } catch (e) {
      return null;
    }
  }

  Future<void> _fetchFinancialAccounts() async {
    setState(() {
      _isLoading = true;
      _hasError = false;
      _errorMessage = '';
    });

    try {
      final token = await _getToken();
      if (token == null || token.isEmpty) {
        setState(() {
          _hasError = true;
          _errorMessage = S.current.pleaseLoginFirst;
          _isLoading = false;
        });
        return;
      }

      final response = await _dio.get(
        '${ApiConstants.baseUrl}/saller/financial-accounts-list',
        options: Options(
          headers: {
            'Authorization': 'Bearer $token',
            'Accept': 'application/json',
          },
        ),
      );

      if (response.statusCode == 200) {
        final Map<String, dynamic> data = response.data;

        if (data['status'] == 200 && data['data'] != null) {
          final Map<String, dynamic> responseData = data['data'];

          totalRevenue = double.tryParse(responseData['total_account']?.toString() ?? '0') ?? 0;

          final List<dynamic> monthlyOrdersList = responseData['monthly_orders'] ?? [];

          if (monthlyOrdersList.isNotEmpty) {
            totalOrders = 0;
            monthlyOrderCounts.clear();
            monthlyProfits.clear();
            allOrders.clear();

            for (var monthData in monthlyOrdersList) {
              int monthNumber = monthData['month'] ?? 0;
              int year = monthData['year'] ?? 2026;
              double total = double.tryParse(monthData['total']?.toString() ?? '0') ?? 0;
              int count = monthData['count'] ?? 0;

              totalOrders += count;

              String monthName = _getMonthName(monthNumber);
              String yearMonth = "$monthName $year";

              monthlyProfits.add(MonthlyProfit(
                month: yearMonth,
                profit: total,
              ));

              monthlyOrderCounts.add(MonthlyOrderCount(
                month: yearMonth,
                count: count,
              ));

              _generateMockOrdersForMonth(monthName, year, count, total);
            }

            monthlyOrderCounts.sort((a, b) =>
                _extractMonthNumber(a.month).compareTo(_extractMonthNumber(b.month))
            );
            monthlyProfits.sort((a, b) =>
                _extractMonthNumber(a.month).compareTo(_extractMonthNumber(b.month))
            );
            allOrders.sort((a, b) => b.date.compareTo(a.date));

            setState(() {
              _isLoading = false;
            });
          } else {
            setState(() {
              totalRevenue = 0;
              totalOrders = 0;
              monthlyOrderCounts = [];
              monthlyProfits = [];
              allOrders = [];
              _isLoading = false;
            });
          }
        } else {
          setState(() {
            _hasError = true;
            _errorMessage = data['message'] ?? S.current.defaultError;
            _isLoading = false;
          });
        }
      } else {
        setState(() {
          _hasError = true;
          _errorMessage = S.current.serverError;
          _isLoading = false;
        });
      }
    } on DioException catch (e) {
      String errorMessage = _handleDioError(e);
      setState(() {
        _hasError = true;
        _errorMessage = errorMessage;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _hasError = true;
        _errorMessage = S.current.defaultError;
        _isLoading = false;
      });
    }
  }

  String _handleDioError(DioException e) {
    if (e.response != null) {
      try {
        final data = e.response?.data as Map<String, dynamic>;
        if (data['message'] != null) {
          return data['message'].toString();
        }
      } catch (_) {}

      switch (e.response?.statusCode) {
        case 400:
          return S.current.invalidData;
        case 401:
          return S.current.sessionExpired;
        case 403:
          return S.current.forbidden;
        case 404:
          return S.current.error;
        case 500:
        case 502:
        case 503:
          return S.current.serverError;
        default:
          return S.current.defaultError;
      }
    } else if (e.type == DioExceptionType.connectionTimeout) {
      return S.current.connectionTimeout;
    } else if (e.type == DioExceptionType.receiveTimeout) {
      return S.current.connectionTimeout;
    } else if (e.type == DioExceptionType.connectionError) {
      return S.current.connectionError;
    } else if (e.type == DioExceptionType.cancel) {
      return S.current.requestCancelled;
    }
    return S.current.defaultError;
  }

  String _getMonthName(int monthNumber) {
    const months = {
      1: 'يناير',
      2: 'فبراير',
      3: 'مارس',
      4: 'أبريل',
      5: 'مايو',
      6: 'يونيو',
      7: 'يوليو',
      8: 'أغسطس',
      9: 'سبتمبر',
      10: 'أكتوبر',
      11: 'نوفمبر',
      12: 'ديسمبر'
    };
    return months[monthNumber] ?? 'غير معروف';
  }

  int _extractMonthNumber(String monthYear) {
    const months = {
      'يناير': 1,
      'فبراير': 2,
      'مارس': 3,
      'أبريل': 4,
      'مايو': 5,
      'يونيو': 6,
      'يوليو': 7,
      'أغسطس': 8,
      'سبتمبر': 9,
      'أكتوبر': 10,
      'نوفمبر': 11,
      'ديسمبر': 12
    };

    for (var entry in months.entries) {
      if (monthYear.contains(entry.key)) {
        return entry.value;
      }
    }
    return 1;
  }

  void _generateMockOrdersForMonth(String monthName, int year, int count, double total) {
    for (int i = 0; i < count; i++) {
      String orderId = "${year}${DateTime.now().millisecondsSinceEpoch % 1000}$i";
      double amount = total / count;
      String date = "$year-${_getMonthNumber(monthName)}-${10 + i}";

      allOrders.add(OrderReport(
        orderId: orderId,
        amount: amount,
        code: "ORDER-${orderId.substring(0, 4)}",
        quantity: 1,
        status: S.current.paid,
        date: date,
        month: monthName,
      ));
    }
  }

  int _getMonthNumber(String monthName) {
    const months = {
      'يناير': 1,
      'فبراير': 2,
      'مارس': 3,
      'أبريل': 4,
      'مايو': 5,
      'يونيو': 6,
      'يوليو': 7,
      'أغسطس': 8,
      'سبتمبر': 9,
      'أكتوبر': 10,
      'نوفمبر': 11,
      'ديسمبر': 12
    };
    return months[monthName] ?? 1;
  }

  @override
  Widget build(BuildContext context) {
    final double screenWidth = MediaQuery.of(context).size.width;
    final s = S.of(context);

    return Scaffold(
      backgroundColor: const Color(0xfffafafa),
      appBar: CustomAppBar(title: s.FinancialAccounts),
      body: _isLoading
          ? _buildShimmerLoading(screenWidth)
          : _hasError
          ? _buildErrorState(screenWidth, s)
          : SingleChildScrollView(
        padding: EdgeInsets.all(screenWidth * 0.04),
        child: Column(
          children: [
            _buildTopContainers(screenWidth, s),
            SizedBox(height: screenWidth * 0.05),
            if (monthlyOrderCounts.isNotEmpty)
              _buildOrdersChart(screenWidth, s)
            else
              _buildEmptyState(screenWidth, s),
            SizedBox(height: screenWidth * 0.06),
          ],
        ),
      ),
    );
  }

  Widget _buildShimmerLoading(double screenWidth) {
    return SingleChildScrollView(
      padding: EdgeInsets.all(screenWidth * 0.04),
      child: Column(
        children: [
          Container(
            height: screenWidth * 0.15,
            decoration: BoxDecoration(
              color: Colors.grey[300],
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          SizedBox(height: screenWidth * 0.05),
          Container(
            height: screenWidth * 0.7,
            decoration: BoxDecoration(
              color: Colors.grey[300],
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorState(double screenWidth, S s) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.error_outline,
            size: screenWidth * 0.15,
            color: Colors.grey,
          ),
          SizedBox(height: screenWidth * 0.04),
          Text(
            _errorMessage,
            style: TextStyle(
              fontSize: screenWidth * 0.035,
              color: Colors.grey,
            ),
            textAlign: TextAlign.center,
          ),
          SizedBox(height: screenWidth * 0.06),
          ElevatedButton(
            onPressed: () {
              _fetchFinancialAccounts();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFFF580E),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: Text(
              s.tryAgain,
              style: TextStyle(
                color: Colors.white,
                fontSize: screenWidth * 0.035,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(double screenWidth, S s) {
    return Container(
      padding: EdgeInsets.all(screenWidth * 0.08),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Icon(
            Icons.bar_chart,
            size: screenWidth * 0.15,
            color: Colors.grey,
          ),
          SizedBox(height: screenWidth * 0.04),
          Text(
            s.errorLoadingCategories,
            style: TextStyle(
              fontSize: screenWidth * 0.04,
              color: Colors.grey,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopContainers(double screenWidth, S s) {
    return GestureDetector(
      onTap: () {
        if (allOrders.isNotEmpty) {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => ProfitDetailsPage(orders: allOrders),
            ),
          );
        }
      },
      child: Container(
        padding: EdgeInsets.all(screenWidth * 0.04),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.grey.withOpacity(0.15),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: EdgeInsets.all(screenWidth * 0.02),
              decoration: BoxDecoration(
                color: const Color(0xFFFF580E).withOpacity(0.2),
                borderRadius: BorderRadius.circular(screenWidth * 5),
              ),
              child: Icon(
                Icons.attach_money,
                color: const Color(0xFFFF580E),
                size: screenWidth * 0.05,
              ),
            ),
            SizedBox(width: screenWidth * 0.02),
            Text(
              s.profitDetails,
              style: TextStyle(
                fontSize: screenWidth * 0.035,
                color: Colors.grey[700],
                fontWeight: FontWeight.w600,
              ),
            ),
            const Spacer(),
            Text(
              '${totalRevenue.toStringAsFixed(2)} ${s.SYP}',
              style: TextStyle(
                fontSize: screenWidth * 0.038,
                fontWeight: FontWeight.bold,
                color: const Color(0xFFFF580E),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOrdersChart(double screenWidth, S s) {
    return Container(
      padding: EdgeInsets.all(screenWidth * 0.04),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.1),
            blurRadius: 10,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            s.monthlyOrders,
            style: TextStyle(
              fontSize: screenWidth * 0.035,
              fontWeight: FontWeight.bold,
            ),
          ),
          SizedBox(height: screenWidth * 0.04),
          SizedBox(
            height: screenWidth * 0.7,
            child: monthlyOrderCounts.isEmpty
                ? Center(
              child: Text(
                s.errorLoadingCategories,
                style: TextStyle(
                  fontSize: screenWidth * 0.035,
                  color: Colors.grey,
                ),
              ),
            )
                : BarChart(
              BarChartData(
                gridData: const FlGridData(show: true),
                titlesData: FlTitlesData(
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      getTitlesWidget: (value, meta) {
                        if (value.toInt() >= 0 && value.toInt() < monthlyOrderCounts.length) {
                          return Padding(
                            padding: const EdgeInsets.only(top: 8.0),
                            child: Text(
                              monthlyOrderCounts[value.toInt()].month.split(' ')[0],
                              style: TextStyle(
                                fontSize: screenWidth * 0.03,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          );
                        }
                        return const Text('');
                      },
                      reservedSize: screenWidth * 0.1,
                    ),
                  ),
                  leftTitles: const AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 40,
                    ),
                  ),
                  topTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  rightTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                ),
                borderData: FlBorderData(show: true),
                barGroups: monthlyOrderCounts
                    .asMap()
                    .entries
                    .map(
                      (e) => BarChartGroupData(
                    x: e.key,
                    barRods: [
                      BarChartRodData(
                        toY: e.value.count.toDouble(),
                        color: const Color(0xffFF580E),
                        width: screenWidth * 0.06,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ],
                  ),
                )
                    .toList(),
                barTouchData: BarTouchData(
                  touchTooltipData: BarTouchTooltipData(
                    getTooltipItem: (group, groupIndex, rod, rodIndex) {
                      return BarTooltipItem(
                        '${monthlyOrderCounts[group.x.toInt()].count} ${s.orderId}',
                        const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}