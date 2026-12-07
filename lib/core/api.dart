import 'dart:convert';
import 'package:http/http.dart' as http;

/// Thin HTTP client for the Champion Footballer backend.
///
/// Same backend the website uses (see web frontend
/// src/lib/clientApiBase.ts):
///   production: https://cfbackend.championfootballer.co.uk
///   local dev : http://localhost:5000
///
/// The website sends the JWT as `Authorization: Bearer <token>` and
/// `credentials: include`; this client mirrors that.
class ApiClient {
  ApiClient({String? baseUrl, this.token})
      : baseUrl = baseUrl ?? ApiClient.productionBaseUrl;

  static const String productionBaseUrl =
      'https://cfbackend.championfootballer.co.uk';
  static const String localBaseUrl = 'http://localhost:5000';

  final String baseUrl;
  String? token;

  Map<String, String> get _headers {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    if (token != null && token!.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }
    return headers;
  }

  Uri _uri(String path, [Map<String, dynamic>? query]) {
    final clean = path.startsWith('/') ? path : '/$path';
    final uri = Uri.parse('$baseUrl$clean');
    if (query == null || query.isEmpty) return uri;
    final q = <String, String>{};
    query.forEach((k, v) {
      if (v != null) q[k] = v.toString();
    });
    return uri.replace(queryParameters: {...uri.queryParameters, ...q});
  }

  dynamic _decode(http.Response res) {
    if (res.body.isEmpty) return null;
    try {
      return jsonDecode(res.body);
    } catch (_) {
      return res.body;
    }
  }

  Never _throw(http.Response res, dynamic body) {
    final message = body is Map
        ? (body['error'] ?? body['message'] ?? 'Request failed (${res.statusCode})')
        : 'Request failed (${res.statusCode})';
    throw ApiException(message.toString(), res.statusCode);
  }

  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    final res = await http.get(_uri(path, query), headers: _headers);
    final body = _decode(res);
    if (res.statusCode >= 200 && res.statusCode < 300) return body;
    _throw(res, body);
  }

  Future<dynamic> post(String path, {Object? body}) async {
    final res = await http.post(
      _uri(path),
      headers: _headers,
      body: body == null ? null : jsonEncode(body),
    );
    final decoded = _decode(res);
    if (res.statusCode >= 200 && res.statusCode < 300) return decoded;
    _throw(res, decoded);
  }

  Future<dynamic> put(String path, {Object? body}) async {
    final res = await http.put(
      _uri(path),
      headers: _headers,
      body: body == null ? null : jsonEncode(body),
    );
    final decoded = _decode(res);
    if (res.statusCode >= 200 && res.statusCode < 300) return decoded;
    _throw(res, decoded);
  }

  Future<dynamic> patch(String path, {Object? body}) async {
    final res = await http.patch(
      _uri(path),
      headers: _headers,
      body: body == null ? null : jsonEncode(body),
    );
    final decoded = _decode(res);
    if (res.statusCode >= 200 && res.statusCode < 300) return decoded;
    _throw(res, decoded);
  }

  Future<dynamic> delete(String path) async {
    final res = await http.delete(_uri(path), headers: _headers);
    final decoded = _decode(res);
    if (res.statusCode >= 200 && res.statusCode < 300) return decoded;
    _throw(res, decoded);
  }
}

class ApiException implements Exception {
  ApiException(this.message, [this.statusCode]);

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}
