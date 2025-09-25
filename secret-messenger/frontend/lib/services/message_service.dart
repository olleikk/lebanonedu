import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:socket_io_client/socket_io_client.dart' as IO;
import 'dart:convert';

import 'auth_service.dart';
import 'encryption_service.dart';

class MessageService extends ChangeNotifier {
  static const String _baseUrl = 'http://localhost:3000/api';
  
  IO.Socket? _socket;
  final List<Message> _messages = [];
  final List<Conversation> _conversations = [];
  bool _isConnected = false;
  String? _error;

  // Getters
  List<Message> get messages => _messages;
  List<Conversation> get conversations => _conversations;
  bool get isConnected => _isConnected;
  String? get error => _error;

  MessageService() {
    _initializeSocket();
  }

  // Initialize WebSocket connection
  void _initializeSocket() {
    try {
      _socket = IO.io('http://localhost:3000', <String, dynamic>{
        'transports': ['websocket'],
        'autoConnect': false,
      });

      _socket!.onConnect((_) {
        debugPrint('Connected to server');
        _isConnected = true;
        notifyListeners();
      });

      _socket!.onDisconnect((_) {
        debugPrint('Disconnected from server');
        _isConnected = false;
        notifyListeners();
      });

      _socket!.onConnectError((error) {
        debugPrint('Connection error: $error');
        _error = 'Connection failed';
        notifyListeners();
      });

      // Listen for new messages
      _socket!.on('new_message', (data) {
        _handleNewMessage(data);
      });

      // Listen for message delivery confirmation
      _socket!.on('message_delivered', (data) {
        _handleMessageDelivered(data);
      });

      // Listen for message read confirmation
      _socket!.on('message_read', (data) {
        _handleMessageRead(data);
      });

      // Listen for typing indicators
      _socket!.on('user_typing', (data) {
        _handleUserTyping(data);
      });

      // Listen for errors
      _socket!.on('error', (data) {
        _error = data['error'];
        notifyListeners();
      });

    } catch (e) {
      debugPrint('Socket initialization error: $e');
      _error = 'Failed to initialize connection';
      notifyListeners();
    }
  }

  // Connect to server with authentication
  Future<void> connect(AuthService authService) async {
    if (_socket == null) return;

    try {
      _socket!.emit('authenticate', {
        'token': authService.token,
      });

      _socket!.on('authenticated', (data) {
        debugPrint('Authentication successful');
        _error = null;
        notifyListeners();
      });

      _socket!.on('auth_error', (data) {
        _error = data['error'];
        notifyListeners();
      });

      _socket!.connect();
    } catch (e) {
      debugPrint('Connection error: $e');
      _error = 'Failed to connect';
      notifyListeners();
    }
  }

  // Disconnect from server
  void disconnect() {
    _socket?.disconnect();
    _isConnected = false;
    notifyListeners();
  }

  // Send message
  Future<bool> sendMessage({
    required String recipientId,
    required String content,
    required EncryptionService encryptionService,
    String messageType = 'text',
    bool isSelfDestruct = false,
    int selfDestructMinutes = 60,
  }) async {
    try {
      // Encrypt message content
      final encryptedData = encryptionService.encryptMessage(content, recipientId);

      // Send via WebSocket
      _socket!.emit('send_message', {
        'recipientId': recipientId,
        'encryptedContent': encryptedData['encryptedContent'],
        'messageType': messageType,
        'isSelfDestruct': isSelfDestruct,
        'selfDestructMinutes': selfDestructMinutes,
      });

      return true;
    } catch (e) {
      debugPrint('Send message error: $e');
      _error = 'Failed to send message';
      notifyListeners();
      return false;
    }
  }

  // Get conversation messages
  Future<List<Message>> getConversationMessages(String recipientId) async {
    try {
      final response = await http.get(
        Uri.parse('$_baseUrl/messages/conversation/$recipientId'),
        headers: {
          'Authorization': 'Bearer ${_getToken()}',
          'Content-Type': 'application/json',
        },
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final messages = (data['messages'] as List)
            .map((msg) => Message.fromJson(msg))
            .toList();
        
        _messages.clear();
        _messages.addAll(messages);
        notifyListeners();
        
        return messages;
      } else {
        _error = 'Failed to load messages';
        notifyListeners();
        return [];
      }
    } catch (e) {
      debugPrint('Get messages error: $e');
      _error = 'Network error';
      notifyListeners();
      return [];
    }
  }

  // Get conversations list
  Future<List<Conversation>> getConversations() async {
    try {
      final response = await http.get(
        Uri.parse('$_baseUrl/messages/conversations'),
        headers: {
          'Authorization': 'Bearer ${_getToken()}',
          'Content-Type': 'application/json',
        },
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final conversations = (data['conversations'] as List)
            .map((conv) => Conversation.fromJson(conv))
            .toList();
        
        _conversations.clear();
        _conversations.addAll(conversations);
        notifyListeners();
        
        return conversations;
      } else {
        _error = 'Failed to load conversations';
        notifyListeners();
        return [];
      }
    } catch (e) {
      debugPrint('Get conversations error: $e');
      _error = 'Network error';
      notifyListeners();
      return [];
    }
  }

  // Mark message as delivered
  void markAsDelivered(String messageId) {
    _socket?.emit('message_delivered', {'messageId': messageId});
  }

  // Mark message as read
  void markAsRead(String messageId) {
    _socket?.emit('message_read', {'messageId': messageId});
  }

  // Send typing indicator
  void sendTypingIndicator(String recipientId, bool isTyping) {
    if (isTyping) {
      _socket?.emit('typing_start', {'recipientId': recipientId});
    } else {
      _socket?.emit('typing_stop', {'recipientId': recipientId});
    }
  }

  // Handle new message received
  void _handleNewMessage(dynamic data) {
    try {
      final message = Message.fromJson(data);
      _messages.add(message);
      notifyListeners();
    } catch (e) {
      debugPrint('Handle new message error: $e');
    }
  }

  // Handle message delivery confirmation
  void _handleMessageDelivered(dynamic data) {
    try {
      final messageId = data['messageId'];
      final messageIndex = _messages.indexWhere((msg) => msg.id == messageId);
      if (messageIndex != -1) {
        _messages[messageIndex] = _messages[messageIndex].copyWith(
          deliveredAt: DateTime.now(),
        );
        notifyListeners();
      }
    } catch (e) {
      debugPrint('Handle message delivered error: $e');
    }
  }

  // Handle message read confirmation
  void _handleMessageRead(dynamic data) {
    try {
      final messageId = data['messageId'];
      final messageIndex = _messages.indexWhere((msg) => msg.id == messageId);
      if (messageIndex != -1) {
        _messages[messageIndex] = _messages[messageIndex].copyWith(
          readAt: DateTime.now(),
        );
        notifyListeners();
      }
    } catch (e) {
      debugPrint('Handle message read error: $e');
    }
  }

  // Handle user typing indicator
  void _handleUserTyping(dynamic data) {
    // Implement typing indicator logic
    notifyListeners();
  }

  // Get auth token (placeholder)
  String _getToken() {
    // In a real app, this would come from the auth service
    return 'placeholder_token';
  }

  // Clear error
  void clearError() {
    _error = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _socket?.disconnect();
    super.dispose();
  }
}

// Message model
class Message {
  final String id;
  final String senderId;
  final String recipientId;
  final String encryptedContent;
  final String messageType;
  final bool isSelfDestruct;
  final DateTime? selfDestructAt;
  final DateTime? deliveredAt;
  final DateTime? readAt;
  final DateTime createdAt;
  final bool isFromMe;

  Message({
    required this.id,
    required this.senderId,
    required this.recipientId,
    required this.encryptedContent,
    required this.messageType,
    required this.isSelfDestruct,
    this.selfDestructAt,
    this.deliveredAt,
    this.readAt,
    required this.createdAt,
    required this.isFromMe,
  });

  factory Message.fromJson(Map<String, dynamic> json) {
    return Message(
      id: json['id'],
      senderId: json['senderId'],
      recipientId: json['recipientId'],
      encryptedContent: json['encryptedContent'],
      messageType: json['messageType'],
      isSelfDestruct: json['isSelfDestruct'] ?? false,
      selfDestructAt: json['selfDestructAt'] != null 
          ? DateTime.parse(json['selfDestructAt']) 
          : null,
      deliveredAt: json['deliveredAt'] != null 
          ? DateTime.parse(json['deliveredAt']) 
          : null,
      readAt: json['readAt'] != null 
          ? DateTime.parse(json['readAt']) 
          : null,
      createdAt: DateTime.parse(json['createdAt']),
      isFromMe: json['isFromMe'] ?? false,
    );
  }

  Message copyWith({
    String? id,
    String? senderId,
    String? recipientId,
    String? encryptedContent,
    String? messageType,
    bool? isSelfDestruct,
    DateTime? selfDestructAt,
    DateTime? deliveredAt,
    DateTime? readAt,
    DateTime? createdAt,
    bool? isFromMe,
  }) {
    return Message(
      id: id ?? this.id,
      senderId: senderId ?? this.senderId,
      recipientId: recipientId ?? this.recipientId,
      encryptedContent: encryptedContent ?? this.encryptedContent,
      messageType: messageType ?? this.messageType,
      isSelfDestruct: isSelfDestruct ?? this.isSelfDestruct,
      selfDestructAt: selfDestructAt ?? this.selfDestructAt,
      deliveredAt: deliveredAt ?? this.deliveredAt,
      readAt: readAt ?? this.readAt,
      createdAt: createdAt ?? this.createdAt,
      isFromMe: isFromMe ?? this.isFromMe,
    );
  }
}

// Conversation model
class Conversation {
  final String userId;
  final String phoneNumber;
  final String? contactName;
  final DateTime lastMessageAt;
  final int messageCount;

  Conversation({
    required this.userId,
    required this.phoneNumber,
    this.contactName,
    required this.lastMessageAt,
    required this.messageCount,
  });

  factory Conversation.fromJson(Map<String, dynamic> json) {
    return Conversation(
      userId: json['userId'],
      phoneNumber: json['phoneNumber'],
      contactName: json['contactName'],
      lastMessageAt: DateTime.parse(json['lastMessageAt']),
      messageCount: json['messageCount'],
    );
  }
}