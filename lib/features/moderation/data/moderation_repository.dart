import 'package:dio/dio.dart';

import '../../../core/network/api_client.dart';
import '../domain/moderation.dart';

/// Reporting content and blocking people, for a signed-in customer.
class ModerationRepository {
  ModerationRepository(this._client);

  final ApiClient _client;

  /// Sends a report to SendAGift's team. Returns the line to show the
  /// person who reported.
  Future<String> report(
    ContentRef target, {
    required String reason,
    String? details,
  }) async {
    try {
      final response = await _client.dio.post<Map<String, dynamic>>(
        '/reports',
        data: {
          'target_type': target.type,
          'target_id': target.id,
          'reason': reason,
          if (details != null && details.trim().isNotEmpty)
            'details': details.trim(),
        },
      );
      return response.data?['message'] as String? ??
          'Thanks for telling us. Our team reviews every report within 24 hours.';
    } on DioException catch (error) {
      throw _client.mapError(error);
    }
  }

  /// Blocks whoever posted [target]. Their posts disappear for this customer
  /// and neither can message the other. SendAGift's team is told too.
  Future<BlockedUser> block(ContentRef target, {String? reason}) async {
    try {
      final response = await _client.dio.post<Map<String, dynamic>>(
        '/blocks',
        data: {
          'target_type': target.type,
          'target_id': target.id,
          'reason': ?reason,
        },
      );
      return BlockedUser.fromJson(response.data ?? const {});
    } on DioException catch (error) {
      throw _client.mapError(error);
    }
  }

  Future<List<BlockedUser>> listBlocked() async {
    try {
      final response = await _client.dio.get<Map<String, dynamic>>('/blocks');
      final items = response.data?['items'];
      if (items is! List) return const [];
      return items
          .whereType<Map<String, dynamic>>()
          .map(BlockedUser.fromJson)
          .toList(growable: false);
    } on DioException catch (error) {
      throw _client.mapError(error);
    }
  }

  Future<void> unblock(String blockId) async {
    try {
      await _client.dio.delete<dynamic>('/blocks/$blockId');
    } on DioException catch (error) {
      throw _client.mapError(error);
    }
  }
}
