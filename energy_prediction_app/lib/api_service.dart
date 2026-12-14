import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';

class ApiException implements Exception {
  ApiException(this.message);
  final String message;
  @override
  String toString() => message;
}

class ApiService {
  ApiService(this.baseUrl);
  final String baseUrl;
  static const _timeout = Duration(seconds: 20);

  Uri _uri(String path) =>
      Uri.parse('${baseUrl.replaceAll(RegExp(r'/+$'), '')}$path');

  Future<bool> health() async {
    try {
      final r = await http.get(_uri('/health')).timeout(_timeout);
      return r.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  /// One request returns a prediction for every input.
  Future<List<double>> predictBatch(List<PredictInput> items) async {
    try {
      final r = await http
          .post(
            _uri('/predict_batch'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'items': items.map((e) => e.toApi()).toList()}),
          )
          .timeout(_timeout);
      if (r.statusCode != 200) {
        final body = jsonDecode(r.body) as Map<String, dynamic>;
        throw ApiException(
            body['error']?.toString() ?? 'Server error (${r.statusCode})');
      }
      final data = jsonDecode(r.body) as Map<String, dynamic>;
      return (data['predictions'] as List)
          .map((e) => (e as num).toDouble())
          .toList();
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw ApiException('The server took too long to respond.');
    } on http.ClientException {
      throw ApiException(
          "Can't reach the server. Check the URL in Settings and your connection.");
    } on FormatException {
      throw ApiException('Unexpected response from the server.');
    } catch (_) {
      throw ApiException('Something went wrong. Please try again.');
    }
  }
}
