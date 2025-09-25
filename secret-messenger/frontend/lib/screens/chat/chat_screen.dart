import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../services/message_service.dart';
import '../../services/encryption_service.dart';
import '../../utils/theme.dart';
import '../../models/message.dart';

class ChatScreen extends StatefulWidget {
  final String recipientId;
  final String recipientName;

  const ChatScreen({
    Key? key,
    required this.recipientId,
    required this.recipientName,
  }) : super(key: key);

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  bool _isTyping = false;
  bool _isSelfDestructEnabled = false;

  @override
  void initState() {
    super.initState();
    _loadMessages();
  }

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadMessages() async {
    final messageService = Provider.of<MessageService>(context, listen: false);
    await messageService.getConversationMessages(widget.recipientId);
    
    // Scroll to bottom
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendMessage() async {
    final content = _messageController.text.trim();
    if (content.isEmpty) return;

    final messageService = Provider.of<MessageService>(context, listen: false);
    final encryptionService = Provider.of<EncryptionService>(context, listen: false);

    // Clear input
    _messageController.clear();
    setState(() {
      _isTyping = false;
    });

    // Send message
    final success = await messageService.sendMessage(
      recipientId: widget.recipientId,
      content: content,
      encryptionService: encryptionService,
      isSelfDestruct: _isSelfDestructEnabled,
      selfDestructMinutes: 60,
    );

    if (success) {
      // Scroll to bottom
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollController.hasClients) {
          _scrollController.animateTo(
            _scrollController.position.maxScrollExtent,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
          );
        }
      });
    } else {
      // Show error
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(messageService.error ?? 'Failed to send message'),
          backgroundColor: AppTheme.errorColor,
        ),
      );
    }
  }

  void _onTextChanged(String text) {
    final messageService = Provider.of<MessageService>(context, listen: false);
    
    if (text.isNotEmpty && !_isTyping) {
      setState(() {
        _isTyping = true;
      });
      messageService.sendTypingIndicator(widget.recipientId, true);
    } else if (text.isEmpty && _isTyping) {
      setState(() {
        _isTyping = false;
      });
      messageService.sendTypingIndicator(widget.recipientId, false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.recipientName,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
              ),
            ),
            Text(
              _isSelfDestructEnabled ? 'Secret Chat' : 'Secure Chat',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.normal,
              ),
            ),
          ],
        ),
        backgroundColor: Theme.of(context).primaryColor,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: Icon(
              _isSelfDestructEnabled ? Icons.visibility_off : Icons.visibility,
              color: _isSelfDestructEnabled ? Colors.red : Colors.white,
            ),
            onPressed: () {
              setState(() {
                _isSelfDestructEnabled = !_isSelfDestructEnabled;
              });
            },
          ),
          PopupMenuButton<String>(
            onSelected: (value) {
              switch (value) {
                case 'delete':
                  _showDeleteConversationDialog();
                  break;
                case 'info':
                  _showChatInfo();
                  break;
              }
            },
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: 'info',
                child: Row(
                  children: [
                    Icon(Icons.info_outline),
                    SizedBox(width: 8),
                    Text('Chat Info'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'delete',
                child: Row(
                  children: [
                    Icon(Icons.delete_outline),
                    SizedBox(width: 8),
                    Text('Delete Chat'),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          // Self-destruct indicator
          if (_isSelfDestructEnabled)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
              color: Colors.red.withOpacity(0.1),
              child: Row(
                children: [
                  Icon(
                    Icons.auto_delete,
                    color: Colors.red,
                    size: 16,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Secret Chat: Messages will self-destruct after 1 hour',
                    style: TextStyle(
                      color: Colors.red,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          
          // Messages list
          Expanded(
            child: Consumer<MessageService>(
              builder: (context, messageService, child) {
                if (messageService.messages.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.chat_bubble_outline,
                          size: 80,
                          color: Colors.grey[400],
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'No messages yet',
                          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                            color: Colors.grey[600],
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Start the conversation!',
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: Colors.grey[500],
                          ),
                        ),
                      ],
                    ),
                  );
                }

                return ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.all(16),
                  itemCount: messageService.messages.length,
                  itemBuilder: (context, index) {
                    final message = messageService.messages[index];
                    return MessageBubble(
                      message: message,
                      encryptionService: encryptionService,
                    );
                  },
                );
              },
            ),
          ),
          
          // Message input
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Theme.of(context).cardColor,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.1),
                  blurRadius: 4,
                  offset: const Offset(0, -2),
                ),
              ],
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _messageController,
                    onChanged: _onTextChanged,
                    decoration: InputDecoration(
                      hintText: 'Type a message...',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                      filled: true,
                      fillColor: Theme.of(context).scaffoldBackgroundColor,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                    ),
                    maxLines: null,
                    textCapitalization: TextCapitalization.sentences,
                    onSubmitted: (_) => _sendMessage(),
                  ),
                ),
                const SizedBox(width: 8),
                FloatingActionButton(
                  mini: true,
                  onPressed: _sendMessage,
                  child: const Icon(Icons.send),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showDeleteConversationDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Conversation'),
        content: const Text('Are you sure you want to delete this conversation? This action cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(context);
              final messageService = Provider.of<MessageService>(context, listen: false);
              // TODO: Implement delete conversation
              Navigator.pop(context);
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  void _showChatInfo() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Chat Info'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Contact: ${widget.recipientName}'),
            const SizedBox(height: 8),
            Text('Messages: ${Provider.of<MessageService>(context, listen: false).messages.length}'),
            const SizedBox(height: 8),
            Text('Encryption: End-to-end encrypted'),
            const SizedBox(height: 8),
            Text('Self-destruct: ${_isSelfDestructEnabled ? 'Enabled' : 'Disabled'}'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}

class MessageBubble extends StatelessWidget {
  final Message message;
  final EncryptionService encryptionService;

  const MessageBubble({
    Key? key,
    required this.message,
    required this.encryptionService,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final isFromMe = message.isFromMe;
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: isFromMe ? MainAxisAlignment.end : MainAxisAlignment.start,
        children: [
          if (!isFromMe) ...[
            CircleAvatar(
              radius: 16,
              backgroundColor: theme.primaryColor,
              child: Text(
                'U',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: isFromMe
                    ? theme.primaryColor
                    : theme.cardColor,
                borderRadius: BorderRadius.circular(20).copyWith(
                  bottomLeft: isFromMe ? const Radius.circular(20) : const Radius.circular(4),
                  bottomRight: isFromMe ? const Radius.circular(4) : const Radius.circular(20),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.1),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Decrypted message content
                  Text(
                    _decryptMessage(),
                    style: TextStyle(
                      color: isFromMe ? Colors.white : theme.textTheme.bodyLarge?.color,
                      fontSize: 16,
                    ),
                  ),
                  
                  const SizedBox(height: 4),
                  
                  // Message status and time
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _formatTime(message.createdAt),
                        style: TextStyle(
                          color: isFromMe ? Colors.white70 : theme.textTheme.bodySmall?.color,
                          fontSize: 12,
                        ),
                      ),
                      if (isFromMe) ...[
                        const SizedBox(width: 4),
                        _buildMessageStatus(),
                      ],
                    ],
                  ),
                  
                  // Self-destruct indicator
                  if (message.isSelfDestruct) ...[
                    const SizedBox(height: 4),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.auto_delete,
                          size: 12,
                          color: isFromMe ? Colors.white70 : theme.textTheme.bodySmall?.color,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Self-destruct',
                          style: TextStyle(
                            color: isFromMe ? Colors.white70 : theme.textTheme.bodySmall?.color,
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (isFromMe) ...[
            const SizedBox(width: 8),
            CircleAvatar(
              radius: 16,
              backgroundColor: theme.primaryColor,
              child: Text(
                'M',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _decryptMessage() {
    try {
      // In a real implementation, you would decrypt the message here
      // For MVP, we'll return a placeholder
      return 'Decrypted message content';
    } catch (e) {
      return 'Unable to decrypt message';
    }
  }

  Widget _buildMessageStatus() {
    if (message.readAt != null) {
      return const Icon(
        Icons.done_all,
        size: 16,
        color: Colors.white70,
      );
    } else if (message.deliveredAt != null) {
      return const Icon(
        Icons.done_all,
        size: 16,
        color: Colors.white70,
      );
    } else {
      return const Icon(
        Icons.done,
        size: 16,
        color: Colors.white70,
      );
    }
  }

  String _formatTime(DateTime dateTime) {
    final now = DateTime.now();
    final difference = now.difference(dateTime);

    if (difference.inDays > 0) {
      return '${dateTime.day}/${dateTime.month} ${dateTime.hour}:${dateTime.minute.toString().padLeft(2, '0')}';
    } else if (difference.inHours > 0) {
      return '${dateTime.hour}:${dateTime.minute.toString().padLeft(2, '0')}';
    } else {
      return '${dateTime.hour}:${dateTime.minute.toString().padLeft(2, '0')}';
    }
  }
}