const express = require('express');
const { body, validationResult } = require('express-validator');
const { authenticateToken } = require('../middleware/auth');
const { pool } = require('../config/database');
const { enqueueMessage } = require('../config/redis');
const { v4: uuidv4 } = require('uuid');

const router = express.Router();

// Send message
router.post('/send', [
  authenticateToken,
  body('recipientId')
    .isUUID()
    .withMessage('Recipient ID must be a valid UUID'),
  body('encryptedContent')
    .isString()
    .isLength({ min: 1, max: 10000 })
    .withMessage('Encrypted content is required and must be less than 10KB'),
  body('messageType')
    .optional()
    .isIn(['text', 'image', 'voice', 'file'])
    .withMessage('Message type must be one of: text, image, voice, file'),
  body('isSelfDestruct')
    .optional()
    .isBoolean()
    .withMessage('isSelfDestruct must be a boolean'),
  body('selfDestructMinutes')
    .optional()
    .isInt({ min: 1, max: 1440 })
    .withMessage('Self destruct minutes must be between 1 and 1440 (24 hours)')
], async (req, res) => {
  try {
    const errors = validationResult(req);
    if (!errors.isEmpty()) {
      return res.status(400).json({ 
        error: 'Validation failed', 
        details: errors.array() 
      });
    }

    const { 
      recipientId, 
      encryptedContent, 
      messageType = 'text',
      isSelfDestruct = false,
      selfDestructMinutes = 60
    } = req.body;

    const senderId = req.user.id;

    // Verify recipient exists and is verified
    const recipientResult = await pool.query(
      'SELECT id, phone_number FROM users WHERE id = $1 AND is_verified = TRUE',
      [recipientId]
    );

    if (recipientResult.rows.length === 0) {
      return res.status(400).json({ error: 'Recipient not found or not verified' });
    }

    // Check if sender and recipient are contacts
    const contactResult = await pool.query(
      `SELECT 1 FROM contacts c1, contacts c2 
       WHERE c1.user_id = $1 AND c2.user_id = $2 
       AND c1.contact_phone_hash = (SELECT phone_hash FROM users WHERE id = $2)
       AND c2.contact_phone_hash = (SELECT phone_hash FROM users WHERE id = $1)`,
      [senderId, recipientId]
    );

    if (contactResult.rows.length === 0) {
      return res.status(403).json({ error: 'You can only message your contacts' });
    }

    const messageId = uuidv4();
    let selfDestructAt = null;

    if (isSelfDestruct) {
      selfDestructAt = new Date(Date.now() + selfDestructMinutes * 60 * 1000);
    }

    // Insert message into database
    const messageResult = await pool.query(
      `INSERT INTO messages 
       (id, sender_id, recipient_id, encrypted_content, message_type, is_self_destruct, self_destruct_at) 
       VALUES ($1, $2, $3, $4, $5, $6, $7) 
       RETURNING id, created_at`,
      [messageId, senderId, recipientId, encryptedContent, messageType, isSelfDestruct, selfDestructAt]
    );

    const message = messageResult.rows[0];

    // Enqueue message for real-time delivery
    await enqueueMessage(messageId, recipientId, {
      senderId,
      encryptedContent,
      messageType,
      isSelfDestruct,
      selfDestructAt,
      createdAt: message.created_at
    });

    res.json({
      message: 'Message sent successfully',
      messageId: message.id,
      createdAt: message.created_at,
      selfDestructAt
    });
  } catch (error) {
    console.error('Send message error:', error);
    res.status(500).json({ error: 'Failed to send message' });
  }
});

// Get messages between two users
router.get('/conversation/:recipientId', [
  authenticateToken,
  body().custom((value, { req }) => {
    const { recipientId } = req.params;
    if (!recipientId || typeof recipientId !== 'string') {
      throw new Error('Recipient ID is required');
    }
    return true;
  })
], async (req, res) => {
  try {
    const { recipientId } = req.params;
    const senderId = req.user.id;
    const { limit = 50, offset = 0 } = req.query;

    // Verify recipient exists
    const recipientResult = await pool.query(
      'SELECT id FROM users WHERE id = $1 AND is_verified = TRUE',
      [recipientId]
    );

    if (recipientResult.rows.length === 0) {
      return res.status(400).json({ error: 'Recipient not found' });
    }

    // Get messages between sender and recipient
    const messagesResult = await pool.query(
      `SELECT m.id, m.sender_id, m.recipient_id, m.encrypted_content, 
              m.message_type, m.is_self_destruct, m.self_destruct_at,
              m.delivered_at, m.read_at, m.created_at
       FROM messages m
       WHERE ((m.sender_id = $1 AND m.recipient_id = $2) 
              OR (m.sender_id = $2 AND m.recipient_id = $1))
       AND (m.self_destruct_at IS NULL OR m.self_destruct_at > NOW())
       ORDER BY m.created_at DESC
       LIMIT $3 OFFSET $4`,
      [senderId, recipientId, parseInt(limit), parseInt(offset)]
    );

    const messages = messagesResult.rows.map(row => ({
      id: row.id,
      senderId: row.sender_id,
      recipientId: row.recipient_id,
      encryptedContent: row.encrypted_content,
      messageType: row.message_type,
      isSelfDestruct: row.is_self_destruct,
      selfDestructAt: row.self_destruct_at,
      deliveredAt: row.delivered_at,
      readAt: row.read_at,
      createdAt: row.created_at,
      isFromMe: row.sender_id === senderId
    }));

    res.json({
      messages,
      totalMessages: messages.length,
      hasMore: messages.length === parseInt(limit)
    });
  } catch (error) {
    console.error('Get conversation error:', error);
    res.status(500).json({ error: 'Failed to get conversation' });
  }
});

// Mark message as delivered
router.post('/delivered/:messageId', authenticateToken, async (req, res) => {
  try {
    const { messageId } = req.params;
    const userId = req.user.id;

    // Update message delivery status
    const result = await pool.query(
      `UPDATE messages 
       SET delivered_at = CURRENT_TIMESTAMP 
       WHERE id = $1 AND recipient_id = $2 AND delivered_at IS NULL
       RETURNING id`,
      [messageId, userId]
    );

    if (result.rows.length === 0) {
      return res.status(404).json({ error: 'Message not found or already delivered' });
    }

    res.json({ message: 'Message marked as delivered' });
  } catch (error) {
    console.error('Mark delivered error:', error);
    res.status(500).json({ error: 'Failed to mark message as delivered' });
  }
});

// Mark message as read
router.post('/read/:messageId', authenticateToken, async (req, res) => {
  try {
    const { messageId } = req.params;
    const userId = req.user.id;

    // Update message read status
    const result = await pool.query(
      `UPDATE messages 
       SET read_at = CURRENT_TIMESTAMP 
       WHERE id = $1 AND recipient_id = $2 AND read_at IS NULL
       RETURNING id`,
      [messageId, userId]
    );

    if (result.rows.length === 0) {
      return res.status(404).json({ error: 'Message not found or already read' });
    }

    res.json({ message: 'Message marked as read' });
  } catch (error) {
    console.error('Mark read error:', error);
    res.status(500).json({ error: 'Failed to mark message as read' });
  }
});

// Get conversation list (recent conversations)
router.get('/conversations', authenticateToken, async (req, res) => {
  try {
    const userId = req.user.id;
    const { limit = 20 } = req.query;

    const conversationsResult = await pool.query(
      `SELECT DISTINCT 
              CASE 
                WHEN m.sender_id = $1 THEN m.recipient_id
                ELSE m.sender_id
              END as other_user_id,
              u.phone_number,
              c.contact_name,
              MAX(m.created_at) as last_message_at,
              COUNT(m.id) as message_count
       FROM messages m
       JOIN users u ON (CASE WHEN m.sender_id = $1 THEN m.recipient_id ELSE m.sender_id END) = u.id
       LEFT JOIN contacts c ON c.user_id = $1 AND c.contact_phone_hash = u.phone_hash
       WHERE (m.sender_id = $1 OR m.recipient_id = $1)
       AND (m.self_destruct_at IS NULL OR m.self_destruct_at > NOW())
       GROUP BY other_user_id, u.phone_number, c.contact_name
       ORDER BY last_message_at DESC
       LIMIT $2`,
      [userId, parseInt(limit)]
    );

    const conversations = conversationsResult.rows.map(row => ({
      userId: row.other_user_id,
      phoneNumber: row.phone_number,
      contactName: row.contact_name,
      lastMessageAt: row.last_message_at,
      messageCount: parseInt(row.message_count)
    }));

    res.json({
      conversations,
      totalConversations: conversations.length
    });
  } catch (error) {
    console.error('Get conversations error:', error);
    res.status(500).json({ error: 'Failed to get conversations' });
  }
});

// Delete conversation
router.delete('/conversation/:recipientId', authenticateToken, async (req, res) => {
  try {
    const { recipientId } = req.params;
    const userId = req.user.id;

    // Delete messages between sender and recipient
    const result = await pool.query(
      `DELETE FROM messages 
       WHERE ((sender_id = $1 AND recipient_id = $2) 
              OR (sender_id = $2 AND recipient_id = $1))`,
      [userId, recipientId]
    );

    res.json({ 
      message: 'Conversation deleted successfully',
      deletedMessages: result.rowCount
    });
  } catch (error) {
    console.error('Delete conversation error:', error);
    res.status(500).json({ error: 'Failed to delete conversation' });
  }
});

module.exports = router;