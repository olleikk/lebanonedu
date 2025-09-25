import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:encrypt/encrypt.dart';
import 'package:flutter/foundation.dart';

class EncryptionService extends ChangeNotifier {
  static const String _keyStorageKey = 'encryption_key';
  static const String _preSharedKeysKey = 'pre_shared_keys';
  
  final Map<String, String> _preSharedKeys = {};
  String? _deviceKey;
  
  EncryptionService() {
    _initializeEncryption();
  }

  // Initialize encryption with device key
  Future<void> _initializeEncryption() async {
    try {
      // Generate or retrieve device key
      _deviceKey = await _getOrCreateDeviceKey();
      debugPrint('Encryption service initialized');
    } catch (e) {
      debugPrint('Failed to initialize encryption: $e');
    }
  }

  // Get or create device encryption key
  Future<String> _getOrCreateDeviceKey() async {
    // In a real app, you would store this securely
    // For MVP, we'll generate a consistent key based on device
    const key = 'secret_messenger_device_key_2024';
    return sha256.convert(utf8.encode(key)).toString();
  }

  // Generate a random encryption key
  String generateKey() {
    final random = Random.secure();
    final bytes = List<int>.generate(32, (i) => random.nextInt(256));
    return base64Encode(bytes);
  }

  // Encrypt message content
  Map<String, String> encryptMessage(String content, String recipientId) {
    try {
      // Get or generate pre-shared key for this conversation
      final key = _getPreSharedKey(recipientId);
      
      // Create encryptor
      final keyBytes = base64Decode(key);
      final encrypter = Encrypter(AES(keyBytes));
      
      // Encrypt content
      final encrypted = encrypter.encrypt(content);
      
      return {
        'encryptedContent': encrypted.base64,
        'iv': encrypted.iv.base64,
        'keyId': '${_getCurrentUserId()}_$recipientId',
      };
    } catch (e) {
      debugPrint('Encryption error: $e');
      throw Exception('Failed to encrypt message');
    }
  }

  // Decrypt message content
  String decryptMessage(Map<String, String> encryptedData, String senderId) {
    try {
      // Get pre-shared key for this conversation
      final key = _getPreSharedKey(senderId);
      
      // Create decryptor
      final keyBytes = base64Decode(key);
      final encrypter = Encrypter(AES(keyBytes));
      
      // Decrypt content
      final encrypted = Encrypted.fromBase64(encryptedData['encryptedContent']!);
      final iv = IV.fromBase64(encryptedData['iv']!);
      
      return encrypter.decrypt(encrypted, iv: iv);
    } catch (e) {
      debugPrint('Decryption error: $e');
      throw Exception('Failed to decrypt message');
    }
  }

  // Get or generate pre-shared key for conversation
  String _getPreSharedKey(String otherUserId) {
    final currentUserId = _getCurrentUserId();
    final keyId = '${currentUserId}_$otherUserId';
    final reverseKeyId = '${otherUserId}_$currentUserId';
    
    // Check if key exists
    if (_preSharedKeys.containsKey(keyId)) {
      return _preSharedKeys[keyId]!;
    }
    
    if (_preSharedKeys.containsKey(reverseKeyId)) {
      return _preSharedKeys[reverseKeyId]!;
    }
    
    // Generate new key
    final newKey = generateKey();
    _preSharedKeys[keyId] = newKey;
    _preSharedKeys[reverseKeyId] = newKey;
    
    return newKey;
  }

  // Get current user ID (placeholder)
  String _getCurrentUserId() {
    // In a real app, this would come from the auth service
    return 'current_user_id';
  }

  // Hash phone number for contact matching
  String hashPhoneNumber(String phoneNumber) {
    final bytes = utf8.encode(phoneNumber);
    final digest = sha256.convert(bytes);
    return digest.toString();
  }

  // Generate secure random string
  String generateSecureRandom({int length = 32}) {
    final random = Random.secure();
    final bytes = List<int>.generate(length, (i) => random.nextInt(256));
    return base64Encode(bytes);
  }

  // Verify message integrity
  bool verifyMessageIntegrity(Map<String, dynamic> message, String expectedHash) {
    final messageJson = jsonEncode(message);
    final messageHash = sha256.convert(utf8.encode(messageJson)).toString();
    return messageHash == expectedHash;
  }

  // Generate message hash for integrity verification
  String generateMessageHash(Map<String, dynamic> message) {
    final messageJson = jsonEncode(message);
    return sha256.convert(utf8.encode(messageJson)).toString();
  }

  // Rotate encryption key for conversation
  String rotateKey(String otherUserId) {
    final currentUserId = _getCurrentUserId();
    final keyId = '${currentUserId}_$otherUserId';
    final reverseKeyId = '${otherUserId}_$currentUserId';
    
    // Remove old keys
    _preSharedKeys.remove(keyId);
    _preSharedKeys.remove(reverseKeyId);
    
    // Generate new key
    final newKey = generateKey();
    _preSharedKeys[keyId] = newKey;
    _preSharedKeys[reverseKeyId] = newKey;
    
    return keyId;
  }

  // Get encryption status
  bool get isEncryptionEnabled => _deviceKey != null;

  // Get active conversation keys count
  int get activeKeysCount => _preSharedKeys.length ~/ 2; // Divide by 2 because we store both directions
}