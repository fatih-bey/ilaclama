import 'package:dio/dio.dart';
import 'package:mobile_app/api_client.dart';
import 'package:mobile_app/api_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

Dio getApiDio() {
  Dio dio = Dio();
  dio.interceptors.add(InterceptorsWrapper(
    onRequest: (options, handler) async {
      SharedPreferences prefs = await SharedPreferences.getInstance();
      String token = prefs.getString('api_token') ?? '';
      options.headers['Authorization'] = 'Bearer $token';
      return handler.next(options);
    }
  ));
  return dio;
}
