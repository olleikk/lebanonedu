const { pool } = require('../config/database');

class MessageCleanupService {
  constructor() {
    this.cleanupInterval = null;
    this.isRunning = false;
  }

  // Start the cleanup service
  start() {
    if (this.isRunning) {
      console.log('⚠️ Message cleanup service is already running');
      return;
    }

    console.log('🧹 Starting message cleanup service...');
    
    // Run cleanup every 5 minutes
    this.cleanupInterval = setInterval(async () => {
      await this.cleanupExpiredMessages();
    }, 5 * 60 * 1000);

    this.isRunning = true;
    
    // Run initial cleanup
    this.cleanupExpiredMessages();
  }

  // Stop the cleanup service
  stop() {
    if (this.cleanupInterval) {
      clearInterval(this.cleanupInterval);
      this.cleanupInterval = null;
    }
    this.isRunning = false;
    console.log('🛑 Message cleanup service stopped');
  }

  // Clean up expired self-destruct messages
  async cleanupExpiredMessages() {
    try {
      console.log('🧹 Running message cleanup...');
      
      // Delete expired self-destruct messages
      const result = await pool.query(
        `DELETE FROM messages 
         WHERE is_self_destruct = TRUE 
         AND self_destruct_at IS NOT NULL 
         AND self_destruct_at <= NOW()`,
        []
      );

      if (result.rowCount > 0) {
        console.log(`🗑️ Cleaned up ${result.rowCount} expired self-destruct messages`);
      }

      // Clean up old message delivery records (older than 7 days)
      const deliveryResult = await pool.query(
        `DELETE FROM message_delivery 
         WHERE delivered_at < NOW() - INTERVAL '7 days'`,
        []
      );

      if (deliveryResult.rowCount > 0) {
        console.log(`🗑️ Cleaned up ${deliveryResult.rowCount} old delivery records`);
      }

      // Clean up unverified users older than 24 hours
      const userResult = await pool.query(
        `DELETE FROM users 
         WHERE is_verified = FALSE 
         AND created_at < NOW() - INTERVAL '24 hours'`,
        []
      );

      if (userResult.rowCount > 0) {
        console.log(`🗑️ Cleaned up ${userResult.rowCount} unverified users`);
      }

    } catch (error) {
      console.error('❌ Message cleanup error:', error);
    }
  }

  // Manually trigger cleanup
  async manualCleanup() {
    console.log('🧹 Manual cleanup triggered...');
    await this.cleanupExpiredMessages();
  }

  // Get cleanup statistics
  async getCleanupStats() {
    try {
      const stats = await pool.query(`
        SELECT 
          COUNT(*) as total_messages,
          COUNT(CASE WHEN is_self_destruct = TRUE THEN 1 END) as self_destruct_messages,
          COUNT(CASE WHEN is_self_destruct = TRUE AND self_destruct_at <= NOW() THEN 1 END) as expired_messages,
          COUNT(CASE WHEN is_verified = FALSE THEN 1 END) as unverified_users
        FROM messages m
        FULL OUTER JOIN users u ON TRUE
      `);

      return stats.rows[0];
    } catch (error) {
      console.error('Failed to get cleanup stats:', error);
      return null;
    }
  }

  // Clean up specific conversation
  async cleanupConversation(userId1, userId2) {
    try {
      const result = await pool.query(
        `DELETE FROM messages 
         WHERE ((sender_id = $1 AND recipient_id = $2) 
                OR (sender_id = $2 AND recipient_id = $1))`,
        [userId1, userId2]
      );

      console.log(`🗑️ Cleaned up conversation between ${userId1} and ${userId2}: ${result.rowCount} messages`);
      return result.rowCount;
    } catch (error) {
      console.error('Failed to cleanup conversation:', error);
      throw error;
    }
  }

  // Clean up user data (for account deletion)
  async cleanupUserData(userId) {
    try {
      // Delete user's messages
      const messagesResult = await pool.query(
        'DELETE FROM messages WHERE sender_id = $1 OR recipient_id = $1',
        [userId]
      );

      // Delete user's contacts
      const contactsResult = await pool.query(
        'DELETE FROM contacts WHERE user_id = $1',
        [userId]
      );

      // Delete user's delivery records
      const deliveryResult = await pool.query(
        'DELETE FROM message_delivery WHERE recipient_id = $1',
        [userId]
      );

      // Delete user
      const userResult = await pool.query(
        'DELETE FROM users WHERE id = $1',
        [userId]
      );

      console.log(`🗑️ Cleaned up user data for ${userId}:`);
      console.log(`  - Messages: ${messagesResult.rowCount}`);
      console.log(`  - Contacts: ${contactsResult.rowCount}`);
      console.log(`  - Delivery records: ${deliveryResult.rowCount}`);
      console.log(`  - User record: ${userResult.rowCount}`);

      return {
        messages: messagesResult.rowCount,
        contacts: contactsResult.rowCount,
        deliveryRecords: deliveryResult.rowCount,
        userRecord: userResult.rowCount
      };
    } catch (error) {
      console.error('Failed to cleanup user data:', error);
      throw error;
    }
  }
}

// Create singleton instance
const cleanupService = new MessageCleanupService();

module.exports = {
  MessageCleanupService,
  cleanupService
};