import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';

/// Up to 8 parallel connections per host, idle sockets closed after 30 s.
Dio tunePool(Dio dio) => dio
  ..httpClientAdapter = IOHttpClientAdapter(
    createHttpClient: () => HttpClient()
      ..maxConnectionsPerHost = 8
      ..idleTimeout = const Duration(seconds: 30),
  );
