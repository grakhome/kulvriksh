import 'dart:io';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../main.dart';

class PhotoService {
  static final _picker = ImagePicker();

  static Future<String?> pickAndUploadPortrait(String treeId) async {
    final XFile? picked = await _picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 800,
      maxHeight: 800,
      imageQuality: 82,
    );
    if (picked == null) return null;

    final file = File(picked.path);
    final ext = picked.path.split('.').last;
    final fileName = '$treeId/${DateTime.now().millisecondsSinceEpoch}.$ext';

    await supabase.storage.from('portraits').upload(
          fileName,
          file,
          fileOptions: const FileOptions(upsert: true),
        );

    return supabase.storage.from('portraits').getPublicUrl(fileName);
  }
}
