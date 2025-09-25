const crypto = require('crypto');

// Simple encryption utilities for MVP
// In production, you would use the full Signal Protocol implementation

class EncryptionService {
  constructor() {
    this.algorithm = 'aes-256-gcm';
    this.keyLength = 32; // 256 bits
    this.ivLength = 16; // 128 bits
    this.tagLength = 16; // 128 bits
  }

  // Generate a random encryption key
  generateKey() {
    return crypto.randomBytes(this.keyLength);
  }

  // Generate a random IV
  generateIV() {
    return crypto.randomBytes(this.ivLength);
  }

  // Encrypt message content
  encrypt(content, key) {
    try {
      const iv = this.generateIV();
      const cipher = crypto.createCipher(this.algorithm, key);
      cipher.setAAD(Buffer.from('secret-messenger', 'utf8'));
      
      let encrypted = cipher.update(content, 'utf8', 'hex');
      encrypted += cipher.final('hex');
      
      const tag = cipher.getAuthTag();
      
      return {
        encrypted: encrypted,
        iv: iv.toString('hex'),
        tag: tag.toString('hex')
      };
    } catch (error) {
      console.error('Encryption error:', error);
      throw new Error('Failed to encrypt message');
    }
  }

  // Decrypt message content
  decrypt(encryptedData, key) {
    try {
      const decipher = crypto.createDecipher(this.algorithm, key);
      decipher.setAAD(Buffer.from('secret-messenger', 'utf8'));
      decipher.setAuthTag(Buffer.from(encryptedData.tag, 'hex'));
      
      let decrypted = decipher.update(encryptedData.encrypted, 'hex', 'utf8');
      decrypted += decipher.final('utf8');
      
      return decrypted;
    } catch (error) {
      console.error('Decryption error:', error);
      throw new Error('Failed to decrypt message');
    }
  }

  // Generate a key pair for Signal Protocol (simplified)
  generateKeyPair() {
    const keyPair = crypto.generateKeyPairSync('rsa', {
      modulusLength: 2048,
      publicKeyEncoding: {
        type: 'spki',
        format: 'pem'
      },
      privateKeyEncoding: {
        type: 'pkcs8',
        format: 'pem'
      }
    });

    return {
      publicKey: keyPair.publicKey,
      privateKey: keyPair.privateKey,
      keyId: crypto.randomBytes(16).toString('hex')
    };
  }

  // Hash phone number for contact matching
  hashPhoneNumber(phoneNumber) {
    return crypto.createHash('sha256').update(phoneNumber).digest('hex');
  }

  // Generate a secure random string
  generateSecureRandom(length = 32) {
    return crypto.randomBytes(length).toString('hex');
  }

  // Verify message integrity
  verifyMessageIntegrity(message, expectedHash) {
    const messageHash = crypto.createHash('sha256').update(JSON.stringify(message)).digest('hex');
    return messageHash === expectedHash;
  }

  // Generate message hash for integrity verification
  generateMessageHash(message) {
    return crypto.createHash('sha256').update(JSON.stringify(message)).digest('hex');
  }
}

// Pre-shared key management for MVP
class PreSharedKeyManager {
  constructor() {
    this.keys = new Map(); // Store keys temporarily in memory
  }

  // Generate and store a pre-shared key for two users
  generatePreSharedKey(userId1, userId2) {
    const keyId = `${userId1}_${userId2}`;
    const reverseKeyId = `${userId2}_${userId1}`;
    
    const key = crypto.randomBytes(32);
    
    // Store key for both directions
    this.keys.set(keyId, key);
    this.keys.set(reverseKeyId, key);
    
    return {
      keyId,
      key: key.toString('hex')
    };
  }

  // Get pre-shared key for two users
  getPreSharedKey(userId1, userId2) {
    const keyId = `${userId1}_${userId2}`;
    return this.keys.get(keyId);
  }

  // Remove pre-shared key
  removePreSharedKey(userId1, userId2) {
    const keyId = `${userId1}_${userId2}`;
    const reverseKeyId = `${userId2}_${userId1}`;
    
    this.keys.delete(keyId);
    this.keys.delete(reverseKeyId);
  }

  // Clean up expired keys (call this periodically)
  cleanupExpiredKeys() {
    // In a real implementation, you would have expiration timestamps
    // For MVP, we'll keep keys in memory during the session
    console.log(`Active pre-shared keys: ${this.keys.size}`);
  }
}

// Message encryption wrapper
class MessageEncryption {
  constructor() {
    this.encryptionService = new EncryptionService();
    this.keyManager = new PreSharedKeyManager();
  }

  // Encrypt a message for a specific recipient
  encryptMessage(content, senderId, recipientId) {
    try {
      // Get or generate pre-shared key
      let key = this.keyManager.getPreSharedKey(senderId, recipientId);
      
      if (!key) {
        const keyData = this.keyManager.generatePreSharedKey(senderId, recipientId);
        key = Buffer.from(keyData.key, 'hex');
      }

      const encryptedData = this.encryptionService.encrypt(content, key);
      
      return {
        encryptedContent: encryptedData.encrypted,
        iv: encryptedData.iv,
        tag: encryptedData.tag,
        keyId: `${senderId}_${recipientId}`
      };
    } catch (error) {
      console.error('Message encryption error:', error);
      throw new Error('Failed to encrypt message');
    }
  }

  // Decrypt a message from a specific sender
  decryptMessage(encryptedMessage, senderId, recipientId) {
    try {
      const key = this.keyManager.getPreSharedKey(senderId, recipientId);
      
      if (!key) {
        throw new Error('No encryption key found for this conversation');
      }

      const decryptedContent = this.encryptionService.decrypt({
        encrypted: encryptedMessage.encryptedContent,
        iv: encryptedMessage.iv,
        tag: encryptedMessage.tag
      }, key);

      return decryptedContent;
    } catch (error) {
      console.error('Message decryption error:', error);
      throw new Error('Failed to decrypt message');
    }
  }

  // Generate a new encryption key for a conversation
  rotateKey(senderId, recipientId) {
    this.keyManager.removePreSharedKey(senderId, recipientId);
    const keyData = this.keyManager.generatePreSharedKey(senderId, recipientId);
    return keyData.keyId;
  }
}

module.exports = {
  EncryptionService,
  PreSharedKeyManager,
  MessageEncryption
};