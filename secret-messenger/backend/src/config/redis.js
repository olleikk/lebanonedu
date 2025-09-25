const redis = require('redis');
require('dotenv').config();

let client;

async function initializeRedis() {
  try {
    client = redis.createClient({
      host: process.env.REDIS_HOST || 'localhost',
      port: process.env.REDIS_PORT || 6379,
      password: process.env.REDIS_PASSWORD || undefined,
      retry_strategy: (options) => {
        if (options.error && options.error.code === 'ECONNREFUSED') {
          return new Error('The server refused the connection');
        }
        if (options.total_retry_time > 1000 * 60 * 60) {
          return new Error('Retry time exhausted');
        }
        if (options.attempt > 10) {
          return undefined;
        }
        return Math.min(options.attempt * 100, 3000);
      }
    });

    client.on('error', (err) => {
      console.error('Redis Client Error:', err);
    });

    client.on('connect', () => {
      console.log('✅ Redis connected successfully');
    });

    await client.connect();
  } catch (error) {
    console.error('❌ Redis initialization failed:', error);
    throw error;
  }
}

// Message queue functions
async function enqueueMessage(messageId, recipientId, messageData) {
  try {
    const queueKey = `message_queue:${recipientId}`;
    await client.lPush(queueKey, JSON.stringify({
      messageId,
      ...messageData,
      timestamp: Date.now()
    }));
    
    // Set expiration for message queue (24 hours)
    await client.expire(queueKey, 86400);
  } catch (error) {
    console.error('Failed to enqueue message:', error);
    throw error;
  }
}

async function dequeueMessage(recipientId) {
  try {
    const queueKey = `message_queue:${recipientId}`;
    const message = await client.rPop(queueKey);
    return message ? JSON.parse(message) : null;
  } catch (error) {
    console.error('Failed to dequeue message:', error);
    throw error;
  }
}

// User session management
async function setUserSession(userId, socketId) {
  try {
    const sessionKey = `user_session:${userId}`;
    await client.setEx(sessionKey, 3600, socketId); // 1 hour expiration
  } catch (error) {
    console.error('Failed to set user session:', error);
    throw error;
  }
}

async function getUserSession(userId) {
  try {
    const sessionKey = `user_session:${userId}`;
    return await client.get(sessionKey);
  } catch (error) {
    console.error('Failed to get user session:', error);
    return null;
  }
}

async function removeUserSession(userId) {
  try {
    const sessionKey = `user_session:${userId}`;
    await client.del(sessionKey);
  } catch (error) {
    console.error('Failed to remove user session:', error);
    throw error;
  }
}

// Verification code storage
async function setVerificationCode(phoneNumber, code) {
  try {
    const key = `verification:${phoneNumber}`;
    await client.setEx(key, 300, code); // 5 minutes expiration
  } catch (error) {
    console.error('Failed to set verification code:', error);
    throw error;
  }
}

async function getVerificationCode(phoneNumber) {
  try {
    const key = `verification:${phoneNumber}`;
    return await client.get(key);
  } catch (error) {
    console.error('Failed to get verification code:', error);
    return null;
  }
}

async function removeVerificationCode(phoneNumber) {
  try {
    const key = `verification:${phoneNumber}`;
    await client.del(key);
  } catch (error) {
    console.error('Failed to remove verification code:', error);
    throw error;
  }
}

module.exports = {
  client,
  initializeRedis,
  enqueueMessage,
  dequeueMessage,
  setUserSession,
  getUserSession,
  removeUserSession,
  setVerificationCode,
  getVerificationCode,
  removeVerificationCode
};