import '../../ledger/entities/ledger_enums.dart';
import '../capture_copy.dart';
import '../entities/parsed_bill.dart';

enum PostingMode { smart, alwaysConfirm, autoPost }

class PostingDecision {
  const PostingDecision.post() : shouldPost = true, reason = null;
  const PostingDecision.review(this.reason) : shouldPost = false;

  final bool shouldPost;
  final String? reason;
}

class PostingPolicy {
  const PostingPolicy();

  PostingDecision decide({
    required ParsedBill bill,
    required PostingMode mode,
    required bool exactDuplicate,
    required bool suspectedDuplicate,
    CaptureSourceType sourceType = CaptureSourceType.gallery,
  }) {
    if (exactDuplicate) {
      return PostingDecision.review(captureDuplicateMessage(sourceType));
    }
    if (mode == PostingMode.alwaysConfirm) {
      return const PostingDecision.review('当前设置为每笔都确认');
    }
    if (bill.needsReview) {
      return PostingDecision.review(bill.reviewReason ?? '识别结果需要确认');
    }
    if (bill.type == TransactionType.transfer) {
      return const PostingDecision.review('这是一笔转账，请确认后再入账');
    }
    if (suspectedDuplicate) {
      return const PostingDecision.review('发现金额和时间接近的已有记录');
    }
    if (bill.confidence < 0.7 && mode != PostingMode.autoPost) {
      return const PostingDecision.review('识别把握不够，请确认后再入账');
    }
    return const PostingDecision.post();
  }
}
