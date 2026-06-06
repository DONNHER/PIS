import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class StorageRepository {
  final SupabaseClient _client;

  const StorageRepository(this._client);

  /// Upload file bytes directly to Supabase Storage.
  Future<String> uploadFile({
    required List<int> fileBytes,
    required String fileName,
    required String folder,
    String bucketName = 'consignee-documents',
  }) async {
    final filePath = '$folder/$fileName';
    try {
      debugPrint('=== UPLOAD ATTEMPT ===');
      debugPrint('Bucket: $bucketName');
      debugPrint('Path: $filePath');
      debugPrint('Bytes length: ${fileBytes.length}');

      await _client.storage.from(bucketName).uploadBinary(
            filePath,
            Uint8List.fromList(fileBytes),
            fileOptions: const FileOptions(upsert: true),
          );

      final url = _client.storage.from(bucketName).getPublicUrl(filePath);
      debugPrint('Upload success: $url');
      return url;
    } on StorageException catch (e) {
      debugPrint('=== STORAGE EXCEPTION ===');
      debugPrint('Message: ${e.message}');
      rethrow;
    } catch (e) {
      debugPrint('=== UNEXPECTED ERROR ===');
      debugPrint('$e');
      rethrow;
    }
  }

  /// Delete a file from storage using its public URL.
  Future<void> deleteFile(String fileUrl, {String bucketName = 'consignee-documents'}) async {
    try {
      final uri = Uri.parse(fileUrl);
      final pathSegments = uri.pathSegments;
      
      // Attempt to extract the path after the bucket name
      final bucketIndex = pathSegments.indexOf(bucketName);
      if (bucketIndex != -1 && bucketIndex + 1 < pathSegments.length) {
        final filePath = pathSegments.sublist(bucketIndex + 1).join('/');
        await _client.storage.from(bucketName).remove([filePath]);
      }
    } catch (e) {
      debugPrint('Warning: Failed to delete file from storage: $e');
    }
  }
}
