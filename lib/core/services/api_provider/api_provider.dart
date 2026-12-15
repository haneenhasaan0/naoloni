import 'package:dio/dio.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_code/core/app_routes/navigator_key.dart';
import 'package:qr_code/core/services/api_provider/api_constants.dart';
import 'package:qr_code/core/services/local/shared_pref.dart';

class ApiProvider {
  static late Dio dio;

  static void init() {
    dio = Dio(BaseOptions(baseUrl: ApiConstants.baseUrl));
    dio.interceptors.add(InterceptorsWrapper(onError: (error, handler) async {
      // أي خطأ غير 401 (أو طلب اللوجين نفسه): سيبه يعدّي زي ما هو
      if (error.response?.statusCode != 401 || error.requestOptions.path.contains('Login/')) {
        return handler.next(error);
      }
      // الطلب اتعاد قبل كده وبرضو رجع 401 → اطلع للوجين على طول
      if (error.requestOptions.extra['retried'] == true) {
        await _logoutAndGoToLogin();
        return handler.next(error);
      }
      try {
        final res = await Dio(BaseOptions(baseUrl: ApiConstants.baseUrl)).post(
          ApiConstants.refreshToken,
          data: FormData.fromMap({'refeshtoken': SharedPref.getRefToken()}),
        );
        SharedPref.setToken(res.data['accessToken']);
        SharedPref.setRefreshToken(res.data['refreshToken']);
        error.requestOptions.headers['Authorization'] = 'Bearer ${SharedPref.getToken()}';
        error.requestOptions.extra['retried'] = true;
        handler.resolve(await dio.fetch(error.requestOptions));
      } on DioException catch (e) {
        // مفيش اتصال بالسيرفر: مش سبب نطرد اليوزر
        if (e.response == null && e.type != DioExceptionType.badResponse) {
          return handler.next(error);
        }
        await _logoutAndGoToLogin();
        handler.next(error);
      } catch (_) {
        await _logoutAndGoToLogin();
        handler.next(error);
      }
    }));
  }

  static bool _loggingOut = false;

  /// يمسح التوكن ويرجّع اليوزر لشاشة اللوجين (مرة واحدة حتى لو جت كذا 401 مع بعض).
  static Future<void> _logoutAndGoToLogin() async {
    if (_loggingOut) return;
    _loggingOut = true;
    try {
      await SharedPref.clearAuth();
      final context = rootNavigatorKey.currentContext;
      if (context != null && context.mounted) {
        GoRouter.of(context).go('/login');
      }
    } finally {
      Future.delayed(const Duration(seconds: 2), () => _loggingOut = false);
    }
  }

  static Future<Response<dynamic>> post({
    required String endPoint,
    Object? data,
    Map<String, dynamic>? queryParam,
    Map<String, dynamic>? header,
  }) async {
    return await dio.post(
      endPoint,
      data: data,
      queryParameters: queryParam,
      options: Options(headers: header),
    );
  }
  static Future<Response<dynamic>> put({
    required String endPoint,
    Object? data,
    Map<String, dynamic>? queryParam,
    Map<String, dynamic>? header,
    ProgressCallback? onSendProgress,
  }) async {
    return await dio.put(
      endPoint,
      data: data,
      queryParameters: queryParam,
      options: Options(headers: header),
      onSendProgress: onSendProgress,
    );
  }
  static Future<Response<dynamic>> delete({
    required String endPoint,
    Object? data,
    Map<String, dynamic>? queryParam,
    Map<String, dynamic>? header,
  }) async {
    return await dio.delete(
      endPoint,
      data: data,
      queryParameters: queryParam,
      options: Options(headers: header),
    );
  }
  static Future<Response<dynamic>> get({
    required String endPoint,
    Object? data,
    Map<String, dynamic>? queryParam,
    Map<String, dynamic>? header,
  }) async {
    return await dio.get(
      endPoint,
      data: data,
      queryParameters: queryParam,
      options: Options(headers: header),
    );
  }
  static Future<Response<dynamic>> patch({
    required String endPoint,
    Object? data,
    Map<String, dynamic>? queryParam,
    Map<String, dynamic>? header,
  }) async {
    return await dio.patch(
      endPoint,
      data: data,
      queryParameters: queryParam,
      options: Options(headers: header),
    );
  }

}
