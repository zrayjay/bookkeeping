/// 把相册或相机给出的图片整理成识别链路能稳定处理的格式。
abstract class CaptureImageNormalizer {
  Future<String> normalize(String sourcePath);
}
