import 'package:equatable/equatable.dart';

class SellerCompleteRegisterState extends Equatable {
  final bool isLoading;
  final Map<String, String> errors;
  final bool isSuccess;
  final String? serverError;
  final bool showGlobalError;
  final Map<String, dynamic>? formData;
  final bool? shouldShowFinalDialog;

  const SellerCompleteRegisterState({
    this.isLoading = false,
    this.errors = const {},
    this.isSuccess = false,
    this.serverError,
    this.showGlobalError = false,
    this.formData,
    this.shouldShowFinalDialog,
  });

  SellerCompleteRegisterState copyWith({
    bool? isLoading,
    Map<String, String>? errors,
    bool? isSuccess,
    String? serverError,
    bool? showGlobalError,
    Map<String, dynamic>? formData,
    bool? shouldShowFinalDialog,
  }) {
    return SellerCompleteRegisterState(
      isLoading: isLoading ?? this.isLoading,
      errors: errors ?? this.errors,
      isSuccess: isSuccess ?? this.isSuccess,
      serverError: serverError ?? this.serverError,
      showGlobalError: showGlobalError ?? this.showGlobalError,
      formData: formData ?? this.formData,
      shouldShowFinalDialog: shouldShowFinalDialog ?? this.shouldShowFinalDialog,
    );
  }

  @override
  List<Object> get props => [
    isLoading,
    errors,
    isSuccess,
    serverError ?? '',
    showGlobalError,
    formData ?? {},
    shouldShowFinalDialog ?? false,
  ];
}
