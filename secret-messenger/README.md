# Secret Messenger MVP

A privacy-first messenger that uses phone numbers for onboarding (easy adoption, like WhatsApp), but ensures end-to-end secrecy and minimum data exposure.

## 🎯 Core Value Proposition

- **Privacy-First**: End-to-end encryption with minimal data storage
- **Frictionless Onboarding**: Just phone number, no email or profile required
- **Self-Destruct Messages**: Optional secret chats with automatic deletion
- **Minimal Metadata**: Only essential routing information stored temporarily

## 🚀 MVP Features

### ✅ Core MVP (Must-Have)

- **Phone Number Registration**: SMS verification using Twilio
- **Contact Discovery**: Local contact sync with hashed phone number matching
- **1:1 Messaging**: Real-time encrypted text messages
- **Read & Delivery Indicators**: Single tick (delivered), double tick (read)
- **Self-Destruct Mode**: Optional secret chats with auto-deletion
- **Minimal Metadata Storage**: No message storage after delivery

### ⚡ Nice-to-Have (Post-MVP)

- Group chats (small, encrypted groups)
- Encrypted media sharing (photos, voice notes)
- Multi-device support (QR code linking)
- Hidden chats with PIN/fingerprint lock
- Disappearing messages by default

## 🏗️ Technical Architecture

### Backend Stack
- **Runtime**: Node.js
- **Framework**: Express.js
- **Database**: PostgreSQL
- **Cache/Queue**: Redis
- **Real-time**: Socket.IO
- **SMS**: Twilio
- **Encryption**: Signal Protocol (simplified)

### Frontend Stack
- **Framework**: Flutter
- **State Management**: Provider
- **HTTP**: http package
- **WebSocket**: socket_io_client
- **Encryption**: crypto + encrypt packages
- **Storage**: flutter_secure_storage

## 📁 Project Structure

```
secret-messenger/
├── backend/                 # Node.js backend
│   ├── src/
│   │   ├── config/         # Database & Redis config
│   │   ├── controllers/    # Route handlers
│   │   ├── middleware/    # Auth middleware
│   │   ├── models/        # Data models
│   │   ├── routes/        # API routes
│   │   ├── services/      # Business logic
│   │   └── utils/         # Utilities
│   ├── package.json
│   └── README.md
├── frontend/               # Flutter app
│   ├── lib/
│   │   ├── screens/       # UI screens
│   │   ├── services/     # API services
│   │   ├── models/       # Data models
│   │   ├── widgets/     # Reusable widgets
│   │   └── utils/       # Utilities
│   ├── pubspec.yaml
│   └── README.md
└── docs/                   # Documentation
```

## 🚀 Quick Start

### Prerequisites

- Node.js 18+
- Flutter 3.0+
- PostgreSQL 13+
- Redis 6+
- Twilio account (for SMS)

### Backend Setup

1. **Install dependencies**:
   ```bash
   cd backend
   npm install
   ```

2. **Configure environment**:
   ```bash
   cp .env.example .env
   # Edit .env with your configuration
   ```

3. **Start services**:
   ```bash
   # Start PostgreSQL and Redis
   # Update .env with your database credentials
   
   # Start the server
   npm run dev
   ```

### Frontend Setup

1. **Install Flutter dependencies**:
   ```bash
   cd frontend
   flutter pub get
   ```

2. **Run the app**:
   ```bash
   flutter run
   ```

## 🔐 Security Features

### Authentication
- Phone number-based registration with SMS verification
- JWT tokens for session management
- Rate limiting to prevent abuse

### Encryption
- End-to-end encryption using Signal Protocol
- Pre-shared keys for conversation encryption
- Message integrity verification

### Privacy
- Phone numbers hashed for contact matching
- Minimal metadata storage
- Automatic message cleanup
- Self-destruct messages

## 📱 API Endpoints

### Authentication
- `POST /api/auth/request-code` - Request SMS verification
- `POST /api/auth/verify-code` - Verify SMS code
- `POST /api/auth/resend-code` - Resend verification code
- `POST /api/auth/login` - Login with phone number

### Contacts
- `POST /api/contacts/sync` - Sync device contacts
- `GET /api/contacts` - Get user's contacts
- `POST /api/contacts/search` - Search contacts
- `POST /api/contacts/add` - Add contact manually
- `DELETE /api/contacts/:id` - Remove contact

### Messages
- `POST /api/messages/send` - Send encrypted message
- `GET /api/messages/conversation/:id` - Get conversation
- `POST /api/messages/delivered/:id` - Mark as delivered
- `POST /api/messages/read/:id` - Mark as read
- `GET /api/messages/conversations` - Get conversation list
- `DELETE /api/messages/conversation/:id` - Delete conversation

## 🔌 WebSocket Events

### Client → Server
- `authenticate` - Authenticate with JWT
- `send_message` - Send new message
- `message_delivered` - Confirm delivery
- `message_read` - Confirm read
- `typing_start/stop` - Typing indicators

### Server → Client
- `authenticated` - Auth success
- `new_message` - Receive message
- `message_sent` - Send confirmation
- `message_delivered` - Delivery confirmation
- `message_read` - Read confirmation
- `user_typing` - Typing indicator

## 🗄️ Database Schema

### Users Table
```sql
CREATE TABLE users (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  phone_number VARCHAR(20) UNIQUE NOT NULL,
  phone_hash VARCHAR(64) NOT NULL,
  verification_code VARCHAR(6),
  verification_expires_at TIMESTAMP,
  is_verified BOOLEAN DEFAULT FALSE,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  last_seen TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);
```

### Messages Table
```sql
CREATE TABLE messages (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  sender_id UUID REFERENCES users(id),
  recipient_id UUID REFERENCES users(id),
  encrypted_content TEXT NOT NULL,
  message_type VARCHAR(20) DEFAULT 'text',
  is_self_destruct BOOLEAN DEFAULT FALSE,
  self_destruct_at TIMESTAMP,
  delivered_at TIMESTAMP,
  read_at TIMESTAMP,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);
```

### Contacts Table
```sql
CREATE TABLE contacts (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID REFERENCES users(id),
  contact_phone_hash VARCHAR(64) NOT NULL,
  contact_name VARCHAR(100),
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);
```

## 🔒 Privacy Principles

1. **Minimal Data Collection**: Only phone numbers and essential routing
2. **No Message Storage**: Messages deleted after delivery/read
3. **Hashed Contact Matching**: Phone numbers never stored in plain text
4. **Temporary Metadata**: Only routing information stored temporarily
5. **Self-Destruct Default**: Messages auto-delete by default
6. **No Profile Data**: No usernames, avatars, or personal info required

## 🧪 Testing

### Backend Tests
```bash
cd backend
npm test
```

### Frontend Tests
```bash
cd frontend
flutter test
```

## 🚀 Deployment

### Backend Deployment
1. Set `NODE_ENV=production`
2. Use PM2 for process management
3. Set up reverse proxy with Nginx
4. Configure SSL/TLS certificates
5. Set up database backups

### Frontend Deployment
1. Build release APK/IPA
2. Deploy to app stores
3. Configure deep linking
4. Set up push notifications

## 📊 Success Criteria

A user can:
- ✅ Register with phone number
- ✅ Find at least one contact
- ✅ Send and receive encrypted text message
- ✅ Delete chat or enable self-destruct

If these work reliably → **MVP validated** ✅

## 🤝 Contributing

1. Fork the repository
2. Create a feature branch
3. Make your changes
4. Add tests
5. Submit a pull request

## 📄 License

MIT License - see LICENSE file for details.

## 🆘 Support

For questions or issues:
- Create an issue on GitHub
- Check the documentation
- Review the API endpoints

---

**Built with ❤️ for privacy-first communication**