import '../ledger/entities/ledger_enums.dart';

bool isCameraCapture(CaptureSourceType source) => source == CaptureSourceType.camera;

String captureNoun(CaptureSourceType source) => isCameraCapture(source) ? '照片' : '截图';

String captureNote(CaptureSourceType source) => isCameraCapture(source) ? '来自拍照识别' : '来自截图识别';

String captureDuplicateMessage(CaptureSourceType source) => '同一张${captureNoun(source)}已经记过账';

String captureReadFailureMessage(CaptureSourceType source) => '${captureNoun(source)}读取失败';

String captureRecognizeFailureMessage(CaptureSourceType source, Object error) =>
    '${isCameraCapture(source) ? '拍照' : '截图'}识别失败：$error';

EntrySource captureEntrySource(CaptureSourceType source) =>
    isCameraCapture(source) ? EntrySource.camera : EntrySource.screenshot;
