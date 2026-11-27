import 'dart:async';

import 'package:razorpay_flutter/razorpay_flutter.dart';

class PaymentResult {
  final bool success;
  final String? paymentId;
  final String? orderId;
  final String? signature;
  final String? error;

  PaymentResult.ok(this.paymentId, this.orderId, this.signature)
      : success = true,
        error = null;
  PaymentResult.failed(this.error)
      : success = false,
        paymentId = null,
        orderId = null,
        signature = null;
}

/// Opens Razorpay Checkout (UPI, cards, netbanking, wallets) and waits for the result.
class PaymentService {
  static Future<PaymentResult> pay({
    required Map<String, dynamic> razorpay,
    required String storeName,
    required String description,
  }) {
    final completer = Completer<PaymentResult>();
    final rzp = Razorpay();

    void finish(PaymentResult r) {
      if (!completer.isCompleted) completer.complete(r);
      rzp.clear();
    }

    rzp.on(Razorpay.EVENT_PAYMENT_SUCCESS, (PaymentSuccessResponse r) {
      finish(PaymentResult.ok(r.paymentId, r.orderId, r.signature));
    });
    rzp.on(Razorpay.EVENT_PAYMENT_ERROR, (PaymentFailureResponse r) {
      finish(PaymentResult.failed(r.message ?? 'Payment was not completed'));
    });
    rzp.on(Razorpay.EVENT_EXTERNAL_WALLET, (ExternalWalletResponse r) {
      finish(PaymentResult.failed(
          '${r.walletName ?? 'Wallet'} payments are not supported'));
    });

    final prefill =
        Map<String, dynamic>.from(razorpay['prefill'] as Map? ?? {});
    rzp.open({
      'key': razorpay['key_id'],
      'amount': razorpay['amount'],
      'currency': razorpay['currency'] ?? 'INR',
      'order_id': razorpay['order_id'],
      'name': storeName,
      'description': description,
      'prefill': prefill,
      'theme': {'color': '#1B8E3E'},
    });
    return completer.future;
  }
}
