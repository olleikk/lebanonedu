const { enqueueMessage, dequeueMessage, setUserSession, getUserSession, removeUserSession } = require('../config/redis');
const { pool } = require('../config/database');

// Store active socket connections
const activeConnections = new Map();

function initializeSocketHandlers(io) {
  io.on('connection', (socket) => {
    console.log(`🔌 User connected: ${socket.id}`);

    // Handle user authentication
    socket.on('authenticate', async (data) => {
      try {
        const { token } = data;
        if (!token) {
          socket.emit('auth_error', { error: 'Token required' });
          return;
        }

        // Verify JWT token
        const jwt = require('jsonwebtoken');
        const decoded = jwt.verify(token, process.env.JWT_SECRET);
        
        // Verify user exists and is verified
        const userResult = await pool.query(
          'SELECT id, phone_number, is_verified FROM users WHERE id = $1 AND is_verified = TRUE',
          [decoded.userId]
        );

        if (userResult.rows.length === 0) {
          socket.emit('auth_error', { error: 'User not found or not verified' });
          return;
        }

        const user = userResult.rows[0];
        
        // Store user session
        socket.userId = user.id;
        socket.userPhone = user.phone_number;
        activeConnections.set(user.id, socket);
        
        await setUserSession(user.id, socket.id);
        
        // Join user to their personal room
        socket.join(`user_${user.id}`);
        
        // Process any queued messages
        await processQueuedMessages(user.id, socket);
        
        socket.emit('authenticated', {
          userId: user.id,
          phoneNumber: user.phone_number
        });
        
        console.log(`✅ User authenticated: ${user.phone_number} (${socket.id})`);
      } catch (error) {
        console.error('Authentication error:', error);
        socket.emit('auth_error', { error: 'Authentication failed' });
      }
    });

    // Handle sending messages
    socket.on('send_message', async (data) => {
      try {
        if (!socket.userId) {
          socket.emit('error', { error: 'Not authenticated' });
          return;
        }

        const { recipientId, encryptedContent, messageType, isSelfDestruct, selfDestructMinutes } = data;

        // Verify recipient exists
        const recipientResult = await pool.query(
          'SELECT id, phone_number FROM users WHERE id = $1 AND is_verified = TRUE',
          [recipientId]
        );

        if (recipientResult.rows.length === 0) {
          socket.emit('error', { error: 'Recipient not found' });
          return;
        }

        // Check if sender and recipient are contacts
        const contactResult = await pool.query(
          `SELECT 1 FROM contacts c1, contacts c2 
           WHERE c1.user_id = $1 AND c2.user_id = $2 
           AND c1.contact_phone_hash = (SELECT phone_hash FROM users WHERE id = $2)
           AND c2.contact_phone_hash = (SELECT phone_hash FROM users WHERE id = $1)`,
          [socket.userId, recipientId]
        );

        if (contactResult.rows.length === 0) {
          socket.emit('error', { error: 'You can only message your contacts' });
          return;
        }

        const { v4: uuidv4 } = require('uuid');
        const messageId = uuidv4();
        let selfDestructAt = null;

        if (isSelfDestruct) {
          selfDestructAt = new Date(Date.now() + (selfDestructMinutes || 60) * 60 * 1000);
        }

        // Insert message into database
        const messageResult = await pool.query(
          `INSERT INTO messages 
           (id, sender_id, recipient_id, encrypted_content, message_type, is_self_destruct, self_destruct_at) 
           VALUES ($1, $2, $3, $4, $5, $6, $7) 
           RETURNING id, created_at`,
          [messageId, socket.userId, recipientId, encryptedContent, messageType || 'text', isSelfDestruct || false, selfDestructAt]
        );

        const message = messageResult.rows[0];

        // Check if recipient is online
        const recipientSocket = activeConnections.get(recipientId);
        
        if (recipientSocket) {
          // Send message directly to online recipient
          recipientSocket.emit('new_message', {
            messageId: message.id,
            senderId: socket.userId,
            encryptedContent,
            messageType: messageType || 'text',
            isSelfDestruct: isSelfDestruct || false,
            selfDestructAt,
            createdAt: message.created_at
          });
          
          // Mark as delivered immediately
          await pool.query(
            'UPDATE messages SET delivered_at = CURRENT_TIMESTAMP WHERE id = $1',
            [messageId]
          );
        } else {
          // Queue message for offline recipient
          await enqueueMessage(messageId, recipientId, {
            senderId: socket.userId,
            encryptedContent,
            messageType: messageType || 'text',
            isSelfDestruct: isSelfDestruct || false,
            selfDestructAt,
            createdAt: message.created_at
          });
        }

        // Confirm message sent to sender
        socket.emit('message_sent', {
          messageId: message.id,
          createdAt: message.created_at,
          selfDestructAt
        });

      } catch (error) {
        console.error('Send message error:', error);
        socket.emit('error', { error: 'Failed to send message' });
      }
    });

    // Handle message delivery confirmation
    socket.on('message_delivered', async (data) => {
      try {
        if (!socket.userId) {
          socket.emit('error', { error: 'Not authenticated' });
          return;
        }

        const { messageId } = data;

        const result = await pool.query(
          `UPDATE messages 
           SET delivered_at = CURRENT_TIMESTAMP 
           WHERE id = $1 AND recipient_id = $2 AND delivered_at IS NULL
           RETURNING sender_id`,
          [messageId, socket.userId]
        );

        if (result.rows.length > 0) {
          // Notify sender about delivery
          const senderSocket = activeConnections.get(result.rows[0].sender_id);
          if (senderSocket) {
            senderSocket.emit('message_delivered', { messageId });
          }
        }
      } catch (error) {
        console.error('Message delivered error:', error);
      }
    });

    // Handle message read confirmation
    socket.on('message_read', async (data) => {
      try {
        if (!socket.userId) {
          socket.emit('error', { error: 'Not authenticated' });
          return;
        }

        const { messageId } = data;

        const result = await pool.query(
          `UPDATE messages 
           SET read_at = CURRENT_TIMESTAMP 
           WHERE id = $1 AND recipient_id = $2 AND read_at IS NULL
           RETURNING sender_id`,
          [messageId, socket.userId]
        );

        if (result.rows.length > 0) {
          // Notify sender about read
          const senderSocket = activeConnections.get(result.rows[0].sender_id);
          if (senderSocket) {
            senderSocket.emit('message_read', { messageId });
          }
        }
      } catch (error) {
        console.error('Message read error:', error);
      }
    });

    // Handle typing indicators
    socket.on('typing_start', (data) => {
      if (!socket.userId) return;
      
      const { recipientId } = data;
      const recipientSocket = activeConnections.get(recipientId);
      
      if (recipientSocket) {
        recipientSocket.emit('user_typing', {
          userId: socket.userId,
          isTyping: true
        });
      }
    });

    socket.on('typing_stop', (data) => {
      if (!socket.userId) return;
      
      const { recipientId } = data;
      const recipientSocket = activeConnections.get(recipientId);
      
      if (recipientSocket) {
        recipientSocket.emit('user_typing', {
          userId: socket.userId,
          isTyping: false
        });
      }
    });

    // Handle disconnection
    socket.on('disconnect', async () => {
      console.log(`🔌 User disconnected: ${socket.id}`);
      
      if (socket.userId) {
        activeConnections.delete(socket.userId);
        await removeUserSession(socket.userId);
        
        // Update last seen
        await pool.query(
          'UPDATE users SET last_seen = CURRENT_TIMESTAMP WHERE id = $1',
          [socket.userId]
        );
      }
    });
  });
}

// Process queued messages for a user
async function processQueuedMessages(userId, socket) {
  try {
    let message;
    while ((message = await dequeueMessage(userId)) !== null) {
      socket.emit('new_message', {
        messageId: message.messageId,
        senderId: message.senderId,
        encryptedContent: message.encryptedContent,
        messageType: message.messageType,
        isSelfDestruct: message.isSelfDestruct,
        selfDestructAt: message.selfDestructAt,
        createdAt: message.createdAt
      });
      
      // Mark as delivered
      await pool.query(
        'UPDATE messages SET delivered_at = CURRENT_TIMESTAMP WHERE id = $1',
        [message.messageId]
      );
    }
  } catch (error) {
    console.error('Process queued messages error:', error);
  }
}

module.exports = {
  initializeSocketHandlers,
  activeConnections
};