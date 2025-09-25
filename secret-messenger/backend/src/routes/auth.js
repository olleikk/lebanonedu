const express = require('express');
const { body, validationResult } = require('express-validator');
const bcrypt = require('bcrypt');
const jwt = require('jsonwebtoken');
const { v4: uuidv4 } = require('uuid');
const twilio = require('twilio');

const { pool } = require('../config/database');
const { 
  setVerificationCode, 
  getVerificationCode, 
  removeVerificationCode 
} = require('../config/redis');

const router = express.Router();

// Initialize Twilio client
const twilioClient = twilio(
  process.env.TWILIO_ACCOUNT_SID,
  process.env.TWILIO_AUTH_TOKEN
);

// Utility function to hash phone numbers
function hashPhoneNumber(phoneNumber) {
  return bcrypt.hashSync(phoneNumber, 10);
}

// Utility function to verify phone number hash
function verifyPhoneHash(phoneNumber, hash) {
  return bcrypt.compareSync(phoneNumber, hash);
}

// Generate verification code
function generateVerificationCode() {
  return Math.floor(100000 + Math.random() * 900000).toString();
}

// Send SMS verification code
async function sendVerificationSMS(phoneNumber, code) {
  try {
    await twilioClient.messages.create({
      body: `Your Secret Messenger verification code is: ${code}. This code expires in 5 minutes.`,
      from: process.env.TWILIO_PHONE_NUMBER,
      to: phoneNumber
    });
    return true;
  } catch (error) {
    console.error('Failed to send SMS:', error);
    throw new Error('Failed to send verification code');
  }
}

// Request verification code
router.post('/request-code', [
  body('phoneNumber')
    .isMobilePhone()
    .withMessage('Please provide a valid phone number')
    .normalizeMobilePhone()
], async (req, res) => {
  try {
    const errors = validationResult(req);
    if (!errors.isEmpty()) {
      return res.status(400).json({ 
        error: 'Validation failed', 
        details: errors.array() 
      });
    }

    const { phoneNumber } = req.body;
    const phoneHash = hashPhoneNumber(phoneNumber);
    const verificationCode = generateVerificationCode();

    // Check if user already exists
    const existingUser = await pool.query(
      'SELECT id, is_verified FROM users WHERE phone_hash = $1',
      [phoneHash]
    );

    if (existingUser.rows.length > 0 && existingUser.rows[0].is_verified) {
      return res.status(400).json({ 
        error: 'User already exists and is verified' 
      });
    }

    // Store verification code in Redis
    await setVerificationCode(phoneNumber, verificationCode);

    // Send SMS
    await sendVerificationSMS(phoneNumber, verificationCode);

    // Update or create user record
    if (existingUser.rows.length > 0) {
      await pool.query(
        'UPDATE users SET verification_code = $1, verification_expires_at = NOW() + INTERVAL \'5 minutes\', updated_at = CURRENT_TIMESTAMP WHERE phone_hash = $2',
        [verificationCode, phoneHash]
      );
    } else {
      await pool.query(
        'INSERT INTO users (phone_number, phone_hash, verification_code, verification_expires_at) VALUES ($1, $2, $3, NOW() + INTERVAL \'5 minutes\')',
        [phoneNumber, phoneHash, verificationCode]
      );
    }

    res.json({ 
      message: 'Verification code sent successfully',
      expiresIn: '5 minutes'
    });
  } catch (error) {
    console.error('Request code error:', error);
    res.status(500).json({ error: 'Failed to send verification code' });
  }
});

// Verify code and complete registration
router.post('/verify-code', [
  body('phoneNumber')
    .isMobilePhone()
    .withMessage('Please provide a valid phone number')
    .normalizeMobilePhone(),
  body('verificationCode')
    .isLength({ min: 6, max: 6 })
    .isNumeric()
    .withMessage('Verification code must be 6 digits')
], async (req, res) => {
  try {
    const errors = validationResult(req);
    if (!errors.isEmpty()) {
      return res.status(400).json({ 
        error: 'Validation failed', 
        details: errors.array() 
      });
    }

    const { phoneNumber, verificationCode } = req.body;
    const phoneHash = hashPhoneNumber(phoneNumber);

    // Check verification code from Redis
    const storedCode = await getVerificationCode(phoneNumber);
    if (!storedCode || storedCode !== verificationCode) {
      return res.status(400).json({ 
        error: 'Invalid or expired verification code' 
      });
    }

    // Get user from database
    const userResult = await pool.query(
      'SELECT id, phone_number, is_verified FROM users WHERE phone_hash = $1',
      [phoneHash]
    );

    if (userResult.rows.length === 0) {
      return res.status(400).json({ error: 'User not found' });
    }

    const user = userResult.rows[0];

    // Update user as verified
    await pool.query(
      'UPDATE users SET is_verified = TRUE, verification_code = NULL, verification_expires_at = NULL, updated_at = CURRENT_TIMESTAMP WHERE id = $1',
      [user.id]
    );

    // Remove verification code from Redis
    await removeVerificationCode(phoneNumber);

    // Generate JWT token
    const token = jwt.sign(
      { 
        userId: user.id, 
        phoneNumber: user.phone_number 
      },
      process.env.JWT_SECRET,
      { expiresIn: process.env.JWT_EXPIRES_IN || '7d' }
    );

    res.json({
      message: 'Phone number verified successfully',
      token,
      user: {
        id: user.id,
        phoneNumber: user.phone_number,
        isVerified: true
      }
    });
  } catch (error) {
    console.error('Verify code error:', error);
    res.status(500).json({ error: 'Failed to verify code' });
  }
});

// Resend verification code
router.post('/resend-code', [
  body('phoneNumber')
    .isMobilePhone()
    .withMessage('Please provide a valid phone number')
    .normalizeMobilePhone()
], async (req, res) => {
  try {
    const errors = validationResult(req);
    if (!errors.isEmpty()) {
      return res.status(400).json({ 
        error: 'Validation failed', 
        details: errors.array() 
      });
    }

    const { phoneNumber } = req.body;
    const phoneHash = hashPhoneNumber(phoneNumber);

    // Check if user exists and is not verified
    const userResult = await pool.query(
      'SELECT id, is_verified FROM users WHERE phone_hash = $1',
      [phoneHash]
    );

    if (userResult.rows.length === 0) {
      return res.status(400).json({ error: 'User not found' });
    }

    if (userResult.rows[0].is_verified) {
      return res.status(400).json({ error: 'User already verified' });
    }

    const verificationCode = generateVerificationCode();
    await setVerificationCode(phoneNumber, verificationCode);
    await sendVerificationSMS(phoneNumber, verificationCode);

    // Update verification code in database
    await pool.query(
      'UPDATE users SET verification_code = $1, verification_expires_at = NOW() + INTERVAL \'5 minutes\', updated_at = CURRENT_TIMESTAMP WHERE phone_hash = $2',
      [verificationCode, phoneHash]
    );

    res.json({ 
      message: 'Verification code resent successfully',
      expiresIn: '5 minutes'
    });
  } catch (error) {
    console.error('Resend code error:', error);
    res.status(500).json({ error: 'Failed to resend verification code' });
  }
});

// Login (for existing verified users)
router.post('/login', [
  body('phoneNumber')
    .isMobilePhone()
    .withMessage('Please provide a valid phone number')
    .normalizeMobilePhone()
], async (req, res) => {
  try {
    const errors = validationResult(req);
    if (!errors.isEmpty()) {
      return res.status(400).json({ 
        error: 'Validation failed', 
        details: errors.array() 
      });
    }

    const { phoneNumber } = req.body;
    const phoneHash = hashPhoneNumber(phoneNumber);

    // Find verified user
    const userResult = await pool.query(
      'SELECT id, phone_number, is_verified FROM users WHERE phone_hash = $1 AND is_verified = TRUE',
      [phoneHash]
    );

    if (userResult.rows.length === 0) {
      return res.status(401).json({ error: 'User not found or not verified' });
    }

    const user = userResult.rows[0];

    // Update last seen
    await pool.query(
      'UPDATE users SET last_seen = CURRENT_TIMESTAMP WHERE id = $1',
      [user.id]
    );

    // Generate JWT token
    const token = jwt.sign(
      { 
        userId: user.id, 
        phoneNumber: user.phone_number 
      },
      process.env.JWT_SECRET,
      { expiresIn: process.env.JWT_EXPIRES_IN || '7d' }
    );

    res.json({
      message: 'Login successful',
      token,
      user: {
        id: user.id,
        phoneNumber: user.phone_number,
        isVerified: user.is_verified
      }
    });
  } catch (error) {
    console.error('Login error:', error);
    res.status(500).json({ error: 'Failed to login' });
  }
});

module.exports = router;