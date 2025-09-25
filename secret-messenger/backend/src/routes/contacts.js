const express = require('express');
const { body, validationResult } = require('express-validator');
const bcrypt = require('bcrypt');
const { authenticateToken } = require('../middleware/auth');
const { pool } = require('../config/database');

const router = express.Router();

// Utility function to hash phone numbers for contact matching
function hashPhoneNumber(phoneNumber) {
  return bcrypt.hashSync(phoneNumber, 10);
}

// Utility function to verify phone number hash
function verifyPhoneHash(phoneNumber, hash) {
  return bcrypt.compareSync(phoneNumber, hash);
}

// Sync contacts (find existing users from contact list)
router.post('/sync', [
  authenticateToken,
  body('contacts')
    .isArray({ min: 1 })
    .withMessage('Contacts must be an array'),
  body('contacts.*.phoneNumber')
    .isMobilePhone()
    .withMessage('Each contact must have a valid phone number'),
  body('contacts.*.name')
    .optional()
    .isString()
    .isLength({ max: 100 })
    .withMessage('Contact name must be a string with max 100 characters')
], async (req, res) => {
  try {
    const errors = validationResult(req);
    if (!errors.isEmpty()) {
      return res.status(400).json({ 
        error: 'Validation failed', 
        details: errors.array() 
      });
    }

    const { contacts } = req.body;
    const userId = req.user.id;
    const foundContacts = [];

    // Process each contact
    for (const contact of contacts) {
      const { phoneNumber, name } = contact;
      
      // Hash the phone number for matching
      const phoneHash = hashPhoneNumber(phoneNumber);
      
      // Check if this phone number belongs to a verified user
      const userResult = await pool.query(
        'SELECT id, phone_number FROM users WHERE phone_hash = $1 AND is_verified = TRUE AND id != $2',
        [phoneHash, userId]
      );

      if (userResult.rows.length > 0) {
        const existingUser = userResult.rows[0];
        
        // Store contact relationship (upsert)
        await pool.query(
          `INSERT INTO contacts (user_id, contact_phone_hash, contact_name) 
           VALUES ($1, $2, $3) 
           ON CONFLICT (user_id, contact_phone_hash) 
           DO UPDATE SET contact_name = $3, created_at = CURRENT_TIMESTAMP`,
          [userId, phoneHash, name || null]
        );

        foundContacts.push({
          id: existingUser.id,
          phoneNumber: existingUser.phone_number,
          name: name || null,
          isRegistered: true
        });
      } else {
        // Contact not registered, but we can still store minimal info
        await pool.query(
          `INSERT INTO contacts (user_id, contact_phone_hash, contact_name) 
           VALUES ($1, $2, $3) 
           ON CONFLICT (user_id, contact_phone_hash) 
           DO UPDATE SET contact_name = $3`,
          [userId, phoneHash, name || null]
        );

        foundContacts.push({
          phoneNumber,
          name: name || null,
          isRegistered: false
        });
      }
    }

    res.json({
      message: 'Contacts synced successfully',
      foundContacts,
      totalContacts: contacts.length,
      registeredContacts: foundContacts.filter(c => c.isRegistered).length
    });
  } catch (error) {
    console.error('Contact sync error:', error);
    res.status(500).json({ error: 'Failed to sync contacts' });
  }
});

// Get user's contacts
router.get('/', authenticateToken, async (req, res) => {
  try {
    const userId = req.user.id;

    const contactsResult = await pool.query(
      `SELECT c.id, c.contact_name, c.created_at,
              u.id as user_id, u.phone_number, u.last_seen
       FROM contacts c
       LEFT JOIN users u ON c.contact_phone_hash = u.phone_hash AND u.is_verified = TRUE
       WHERE c.user_id = $1
       ORDER BY c.created_at DESC`,
      [userId]
    );

    const contacts = contactsResult.rows.map(row => ({
      id: row.id,
      name: row.contact_name,
      phoneNumber: row.phone_number,
      userId: row.user_id,
      isRegistered: !!row.user_id,
      lastSeen: row.last_seen,
      addedAt: row.created_at
    }));

    res.json({
      contacts,
      totalContacts: contacts.length,
      registeredContacts: contacts.filter(c => c.isRegistered).length
    });
  } catch (error) {
    console.error('Get contacts error:', error);
    res.status(500).json({ error: 'Failed to get contacts' });
  }
});

// Search contacts by phone number
router.post('/search', [
  authenticateToken,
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

    // Check if this phone number belongs to a verified user
    const userResult = await pool.query(
      'SELECT id, phone_number, last_seen FROM users WHERE phone_hash = $1 AND is_verified = TRUE AND id != $2',
      [phoneHash, req.user.id]
    );

    if (userResult.rows.length === 0) {
      return res.json({
        found: false,
        message: 'No registered user found with this phone number'
      });
    }

    const user = userResult.rows[0];

    // Check if already in contacts
    const contactResult = await pool.query(
      'SELECT id, contact_name FROM contacts WHERE user_id = $1 AND contact_phone_hash = $2',
      [req.user.id, phoneHash]
    );

    const isAlreadyContact = contactResult.rows.length > 0;

    res.json({
      found: true,
      user: {
        id: user.id,
        phoneNumber: user.phone_number,
        lastSeen: user.last_seen,
        isAlreadyContact
      }
    });
  } catch (error) {
    console.error('Search contact error:', error);
    res.status(500).json({ error: 'Failed to search contact' });
  }
});

// Add contact manually
router.post('/add', [
  authenticateToken,
  body('phoneNumber')
    .isMobilePhone()
    .withMessage('Please provide a valid phone number')
    .normalizeMobilePhone(),
  body('name')
    .optional()
    .isString()
    .isLength({ max: 100 })
    .withMessage('Contact name must be a string with max 100 characters')
], async (req, res) => {
  try {
    const errors = validationResult(req);
    if (!errors.isEmpty()) {
      return res.status(400).json({ 
        error: 'Validation failed', 
        details: errors.array() 
      });
    }

    const { phoneNumber, name } = req.body;
    const phoneHash = hashPhoneNumber(phoneNumber);
    const userId = req.user.id;

    // Check if contact already exists
    const existingContact = await pool.query(
      'SELECT id FROM contacts WHERE user_id = $1 AND contact_phone_hash = $2',
      [userId, phoneHash]
    );

    if (existingContact.rows.length > 0) {
      return res.status(400).json({ error: 'Contact already exists' });
    }

    // Check if this phone number belongs to a verified user
    const userResult = await pool.query(
      'SELECT id, phone_number FROM users WHERE phone_hash = $1 AND is_verified = TRUE AND id != $2',
      [phoneHash, userId]
    );

    const isRegistered = userResult.rows.length > 0;

    // Add contact
    await pool.query(
      'INSERT INTO contacts (user_id, contact_phone_hash, contact_name) VALUES ($1, $2, $3)',
      [userId, phoneHash, name || null]
    );

    res.json({
      message: 'Contact added successfully',
      contact: {
        phoneNumber,
        name: name || null,
        isRegistered
      }
    });
  } catch (error) {
    console.error('Add contact error:', error);
    res.status(500).json({ error: 'Failed to add contact' });
  }
});

// Remove contact
router.delete('/:contactId', authenticateToken, async (req, res) => {
  try {
    const { contactId } = req.params;
    const userId = req.user.id;

    const result = await pool.query(
      'DELETE FROM contacts WHERE id = $1 AND user_id = $2',
      [contactId, userId]
    );

    if (result.rowCount === 0) {
      return res.status(404).json({ error: 'Contact not found' });
    }

    res.json({ message: 'Contact removed successfully' });
  } catch (error) {
    console.error('Remove contact error:', error);
    res.status(500).json({ error: 'Failed to remove contact' });
  }
});

module.exports = router;