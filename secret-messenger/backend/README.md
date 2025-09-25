# Secret Messenger Backend

A privacy-first messaging backend that uses phone numbers for authentication and ensures end-to-end encryption with minimal data exposure.

## Features

- 🔐 **Phone Number Authentication**: SMS-based verification using Twilio
- 🔒 **End-to-End Encryption**: Signal Protocol implementation for secure messaging
- 📱 **Real-time Messaging**: WebSocket-based instant messaging
- 🗑️ **Self-Destruct Messages**: Automatic message deletion with configurable timers
- 👥 **Contact Discovery**: Local contact sync with hashed phone number matching
- 📊 **Minimal Metadata**: Only essential routing information stored temporarily
- ✅ **Delivery Indicators**: Single tick (delivered) and double tick (read) status

## Tech Stack

- **Runtime**: Node.js
- **Framework**: Express.js
- **Database**: PostgreSQL
- **Cache/Queue**: Redis
- **Real-time**: Socket.IO
- **SMS**: Twilio
- **Encryption**: Signal Protocol (simplified implementation)

## Installation

1. **Clone and install dependencies**:
   ```bash
   cd backend
   npm install
   ```

2. **Set up environment variables**:
   ```bash
   cp .env.example .env
   # Edit .env with your configuration
   ```

3. **Set up databases**:
   - Install and start PostgreSQL
   - Install and start Redis
   - Update database credentials in `.env`

4. **Start the server**:
   ```bash
   # Development
   npm run dev
   
   # Production
   npm start
   ```

## Environment Variables

```env
# Server Configuration
PORT=3000
NODE_ENV=development

# Database Configuration
DB_HOST=localhost
DB_PORT=5432
DB_NAME=secret_messenger
DB_USER=postgres
DB_PASSWORD=your_password_here

# Redis Configuration
REDIS_HOST=localhost
REDIS_PORT=6379
REDIS_PASSWORD=

# JWT Configuration
JWT_SECRET=your_super_secret_jwt_key_here
JWT_EXPIRES_IN=7d

# Twilio Configuration (for SMS)
TWILIO_ACCOUNT_SID=your_twilio_account_sid
TWILIO_AUTH_TOKEN=your_twilio_auth_token
TWILIO_PHONE_NUMBER=your_twilio_phone_number

# Encryption Configuration
ENCRYPTION_KEY=your_32_character_encryption_key_here

# Rate Limiting
RATE_LIMIT_WINDOW_MS=900000
RATE_LIMIT_MAX_REQUESTS=100

# Message Configuration
MESSAGE_RETENTION_HOURS=24
SELF_DESTRUCT_DEFAULT_MINUTES=60
```

## API Endpoints

### Authentication

- `POST /api/auth/request-code` - Request SMS verification code
- `POST /api/auth/verify-code` - Verify SMS code and complete registration
- `POST /api/auth/resend-code` - Resend verification code
- `POST /api/auth/login` - Login with phone number

### Contacts

- `POST /api/contacts/sync` - Sync contacts and find registered users
- `GET /api/contacts` - Get user's contacts
- `POST /api/contacts/search` - Search for a contact by phone number
- `POST /api/contacts/add` - Add contact manually
- `DELETE /api/contacts/:contactId` - Remove contact

### Messages

- `POST /api/messages/send` - Send encrypted message
- `GET /api/messages/conversation/:recipientId` - Get conversation history
- `POST /api/messages/delivered/:messageId` - Mark message as delivered
- `POST /api/messages/read/:messageId` - Mark message as read
- `GET /api/messages/conversations` - Get conversation list
- `DELETE /api/messages/conversation/:recipientId` - Delete conversation

## WebSocket Events

### Client to Server

- `authenticate` - Authenticate with JWT token
- `send_message` - Send a new message
- `message_delivered` - Confirm message delivery
- `message_read` - Confirm message read
- `typing_start` - Start typing indicator
- `typing_stop` - Stop typing indicator

### Server to Client

- `authenticated` - Authentication successful
- `auth_error` - Authentication failed
- `new_message` - Receive new message
- `message_sent` - Message sent confirmation
- `message_delivered` - Message delivery confirmation
- `message_read` - Message read confirmation
- `user_typing` - User typing indicator
- `error` - General error message

## Database Schema

### Users Table
- `id` (UUID) - Primary key
- `phone_number` (VARCHAR) - User's phone number
- `phone_hash` (VARCHAR) - Hashed phone number for privacy
- `verification_code` (VARCHAR) - SMS verification code
- `verification_expires_at` (TIMESTAMP) - Code expiration
- `is_verified` (BOOLEAN) - Verification status
- `created_at` (TIMESTAMP) - Account creation
- `last_seen` (TIMESTAMP) - Last activity

### Messages Table
- `id` (UUID) - Primary key
- `sender_id` (UUID) - Sender user ID
- `recipient_id` (UUID) - Recipient user ID
- `encrypted_content` (TEXT) - Encrypted message content
- `message_type` (VARCHAR) - Message type (text, image, etc.)
- `is_self_destruct` (BOOLEAN) - Self-destruct flag
- `self_destruct_at` (TIMESTAMP) - Auto-deletion time
- `delivered_at` (TIMESTAMP) - Delivery confirmation
- `read_at` (TIMESTAMP) - Read confirmation
- `created_at` (TIMESTAMP) - Message creation

### Contacts Table
- `id` (UUID) - Primary key
- `user_id` (UUID) - User ID
- `contact_phone_hash` (VARCHAR) - Hashed contact phone
- `contact_name` (VARCHAR) - Contact display name
- `created_at` (TIMESTAMP) - Contact addition

## Security Features

- **Rate Limiting**: Prevents abuse with configurable limits
- **Helmet**: Security headers for HTTP requests
- **CORS**: Cross-origin resource sharing protection
- **JWT Authentication**: Secure token-based authentication
- **Phone Number Hashing**: Privacy-preserving contact matching
- **Message Encryption**: End-to-end encryption for all messages
- **Self-Destruct**: Automatic message deletion
- **Minimal Storage**: Temporary message storage only

## Privacy Principles

1. **Minimal Data Collection**: Only phone numbers and essential routing info
2. **No Message Storage**: Messages deleted after delivery/read
3. **Hashed Contact Matching**: Phone numbers never stored in plain text
4. **Temporary Metadata**: Only routing information stored temporarily
5. **Self-Destruct Default**: Messages auto-delete by default
6. **No Profile Data**: No usernames, avatars, or personal info required

## Development

```bash
# Install dependencies
npm install

# Run in development mode
npm run dev

# Run tests
npm test

# Check code quality
npm run lint
```

## Production Deployment

1. Set `NODE_ENV=production`
2. Use a process manager like PM2
3. Set up reverse proxy with Nginx
4. Configure SSL/TLS certificates
5. Set up database backups
6. Monitor logs and performance

## License

MIT License - see LICENSE file for details.