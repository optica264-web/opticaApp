import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;

/// Equivalente mobile de CloudinaryServicio (Python), pero SIN el
/// api_secret — en la app usamos un "unsigned upload preset" configurado
/// en el dashboard de Cloudinary, que permite subir sin exponer
/// credenciales sensibles dentro del APK.
class CloudinaryService {
  final String cloudName;
  final String uploadPreset;

  CloudinaryService({required this.cloudName, required this.uploadPreset});

  /// Sube una imagen y devuelve la URL segura (https), lista para
  /// guardar en `imagenes_productos.url` — mismo campo que ya usa
  /// tu app de escritorio.
  Future<String> subirImagen(File imagen) async {
    final url = Uri.parse(
      'https://api.cloudinary.com/v1_1/$cloudName/image/upload',
    );

    final request = http.MultipartRequest('POST', url)
      ..fields['upload_preset'] = uploadPreset
      ..files.add(await http.MultipartFile.fromPath('file', imagen.path));

    final streamedResponse = await request.send();
    final response = await http.Response.fromStream(streamedResponse);

    if (response.statusCode != 200) {
      throw Exception(
        'Error al subir la imagen a Cloudinary (${response.statusCode}): '
        '${response.body}',
      );
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    return data['secure_url'] as String;
  }
}