import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../services/contact_service.dart';
import '../../services/auth_service.dart';
import '../../services/encryption_service.dart';
import '../../utils/theme.dart';
import '../chat/chat_screen.dart';

class ContactsScreen extends StatefulWidget {
  const ContactsScreen({Key? key}) : super(key: key);

  @override
  State<ContactsScreen> createState() => _ContactsScreenState();
}

class _ContactsScreenState extends State<ContactsScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('Contacts'),
        backgroundColor: Theme.of(context).primaryColor,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.sync),
            onPressed: _syncContacts,
          ),
        ],
      ),
      body: Column(
        children: [
          // Search bar
          Container(
            padding: const EdgeInsets.all(16),
            child: TextField(
              controller: _searchController,
              onChanged: (value) {
                setState(() {
                  _searchQuery = value;
                });
              },
              decoration: InputDecoration(
                hintText: 'Search contacts...',
                prefixIcon: const Icon(Icons.search),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                filled: true,
                fillColor: Theme.of(context).cardColor,
              ),
            ),
          ),
          
          // Contacts list
          Expanded(
            child: Consumer<ContactService>(
              builder: (context, contactService, child) {
                if (contactService.isLoading) {
                  return const Center(
                    child: CircularProgressIndicator(),
                  );
                }

                if (contactService.error != null) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.error_outline,
                          size: 80,
                          color: AppTheme.errorColor,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Error loading contacts',
                          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                            color: AppTheme.errorColor,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          contactService.error!,
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: Colors.grey[600],
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 24),
                        ElevatedButton(
                          onPressed: _syncContacts,
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  );
                }

                // Filter contacts based on search query
                final filteredContacts = contactService.contacts.where((contact) {
                  if (_searchQuery.isEmpty) return true;
                  final name = contact.name ?? '';
                  final phone = contact.phoneNumber ?? '';
                  return name.toLowerCase().contains(_searchQuery.toLowerCase()) ||
                         phone.contains(_searchQuery);
                }).toList();

                if (filteredContacts.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.contacts_outlined,
                          size: 80,
                          color: Colors.grey[400],
                        ),
                        const SizedBox(height: 16),
                        Text(
                          _searchQuery.isEmpty ? 'No contacts found' : 'No matching contacts',
                          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                            color: Colors.grey[600],
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _searchQuery.isEmpty 
                              ? 'Sync your contacts to find friends'
                              : 'Try a different search term',
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: Colors.grey[500],
                          ),
                        ),
                        if (_searchQuery.isEmpty) ...[
                          const SizedBox(height: 24),
                          ElevatedButton.icon(
                            onPressed: _syncContacts,
                            icon: const Icon(Icons.sync),
                            label: const Text('Sync Contacts'),
                          ),
                        ],
                      ],
                    ),
                  );
                }

                return ListView.builder(
                  itemCount: filteredContacts.length,
                  itemBuilder: (context, index) {
                    final contact = filteredContacts[index];
                    return ContactTile(
                      contact: contact,
                      onTap: () {
                        if (contact.isRegistered && contact.userId != null) {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => ChatScreen(
                                recipientId: contact.userId!,
                                recipientName: contact.name ?? contact.phoneNumber!,
                              ),
                            ),
                          );
                        } else {
                          _showContactNotRegisteredDialog(contact);
                        }
                      },
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _showAddContactDialog,
        child: const Icon(Icons.person_add),
      ),
    );
  }

  Future<void> _syncContacts() async {
    final authService = Provider.of<AuthService>(context, listen: false);
    final contactService = Provider.of<ContactService>(context, listen: false);
    final encryptionService = Provider.of<EncryptionService>(context, listen: false);

    await contactService.syncContacts(authService, encryptionService);
  }

  void _showContactNotRegisteredDialog(Contact contact) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Contact Not Registered'),
        content: Text(
          '${contact.name ?? contact.phoneNumber} is not registered on Secret Messenger yet.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _showInviteDialog(contact);
            },
            child: const Text('Invite'),
          ),
        ],
      ),
    );
  }

  void _showInviteDialog(Contact contact) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Invite to Secret Messenger'),
        content: Text(
          'Send an invitation to ${contact.name ?? contact.phoneNumber} to join Secret Messenger for secure, private messaging.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              // TODO: Implement invite functionality
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Invitation sent!'),
                  backgroundColor: AppTheme.successColor,
                ),
              );
            },
            child: const Text('Send Invite'),
          ),
        ],
      ),
    );
  }

  void _showAddContactDialog() {
    final phoneController = TextEditingController();
    final nameController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Add Contact'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              decoration: const InputDecoration(
                labelText: 'Name (optional)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: phoneController,
              decoration: const InputDecoration(
                labelText: 'Phone Number',
                border: OutlineInputBorder(),
                hintText: '+1234567890',
              ),
              keyboardType: TextInputType.phone,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () async {
              final phoneNumber = phoneController.text.trim();
              final name = nameController.text.trim();

              if (phoneNumber.isNotEmpty) {
                Navigator.pop(context);
                
                final authService = Provider.of<AuthService>(context, listen: false);
                final contactService = Provider.of<ContactService>(context, listen: false);
                
                final success = await contactService.addContact(
                  phoneNumber,
                  name.isNotEmpty ? name : null,
                  authService,
                );

                if (success) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Contact added successfully'),
                      backgroundColor: AppTheme.successColor,
                    ),
                  );
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(contactService.error ?? 'Failed to add contact'),
                      backgroundColor: AppTheme.errorColor,
                    ),
                  );
                }
              }
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }
}

class ContactTile extends StatelessWidget {
  final Contact contact;
  final VoidCallback onTap;

  const ContactTile({
    Key? key,
    required this.contact,
    required this.onTap,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: contact.isRegistered 
            ? Theme.of(context).primaryColor 
            : Colors.grey,
        child: Text(
          (contact.name ?? contact.phoneNumber!).substring(0, 1).toUpperCase(),
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      title: Text(
        contact.name ?? contact.phoneNumber!,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            contact.phoneNumber!,
            style: TextStyle(
              color: Colors.grey[600],
              fontSize: 12,
            ),
          ),
          if (contact.isRegistered)
            Text(
              'Registered on Secret Messenger',
              style: TextStyle(
                color: AppTheme.successColor,
                fontSize: 10,
                fontWeight: FontWeight.w500,
              ),
            )
          else
            Text(
              'Not registered yet',
              style: TextStyle(
                color: Colors.grey[500],
                fontSize: 10,
              ),
            ),
        ],
      ),
      trailing: contact.isRegistered
          ? Icon(
              Icons.chat_bubble_outline,
              color: Theme.of(context).primaryColor,
            )
          : Icon(
              Icons.person_add,
              color: Colors.grey[400],
            ),
      onTap: onTap,
    );
  }
}