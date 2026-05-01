import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'SellerCompleteRegisterEvent.dart';

class SellerCompleteRegisterSubmitted extends SellerCompleteRegisterEvent {
  final Map<String, dynamic> formData;
  final BuildContext context;
  final String? commercialRegisterFilePath;
  final Uint8List? commercialRegisterBytes;
  final String? commercialRegisterName;

  const SellerCompleteRegisterSubmitted(
      this.formData,
      this.context, {
        this.commercialRegisterFilePath,
        this.commercialRegisterBytes,
        this.commercialRegisterName,
      });

  @override
  List<Object> get props => [formData, context];
}
