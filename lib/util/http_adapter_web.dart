import 'package:dio/dio.dart';

/// Web build: the browser's own fetch / XHR pool is used as is.
Dio tunePool(Dio dio) => dio;
