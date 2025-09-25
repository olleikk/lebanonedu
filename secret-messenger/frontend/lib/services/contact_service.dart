import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:contacts_service/contacts_service.dart';
import 'package:permission_handler/permission_handler.dart';
import 'dart:convert';

import 'auth_service.dart';
import 'encryption_service.dart';

class ContactService extends ChangeNotifier {
  static const String _baseUrl = 'http://localhost:3000/api';
  
  final List<Contact> _contacts = [];
  final List<Contact> _registeredContacts = [];
  bool _isLoading = false;
  String? _error;

  // Getters
  List<Contact> get contacts => _contacts;
  List<Contact> get registeredContacts => _registeredContacts;
  bool get isLoading => _isLoading;
  String? get error => _error;

  // Request contacts permission
  Future<bool> requestContactsPermission() async {
    try {
      final status = await Permission.contacts.request();
      return status == PermissionStatus.granted;
    } catch (e) {
      debugPrint('Permission request error: $e');
      return false;
    }
  }

  // Check contacts permission
  Future<bool> hasContactsPermission() async {
    try {
      final status = await Permission.contacts.status;
      return status == PermissionStatus.granted;
    } catch (e) {
      debugPrint('Permission check error: $e');
      return false;
    }
  }

  // Get device contacts
  Future<List<DeviceContact>> getDeviceContacts() async {
    try {
      if (!await hasContactsPermission()) {
        if (!await requestContactsPermission()) {
          throw Exception('Contacts permission denied');
        }
      }

      final contacts = await ContactsService.getContacts(
        withThumbnails: false,
        photoHighResolution: false,
      );

      return contacts.map((contact) => DeviceContact(
        name: contact.displayName ?? 'Unknown',
        phoneNumbers: contact.phones?.map((phone) => phone.value ?? '').toList() ?? [],
      )).toList();
    } catch (e) {
      debugPrint('Get device contacts error: $e');
      _error = 'Failed to load contacts';
      notifyListeners();
      return [];
    }
  }

  // Sync contacts with server
  Future<bool> syncContacts(AuthService authService, EncryptionService encryptionService) async {
    try {
      _isLoading = true;
      _error = null;
      notifyListeners();

      // Get device contacts
      final deviceContacts = await getDeviceContacts();
      
      // Prepare contacts for sync
      final contactsToSync = <Map<String, dynamic>>[];
      
      for (final contact in deviceContacts) {
        for (final phoneNumber in contact.phoneNumbers) {
          if (phoneNumber.isNotEmpty) {
            contactsToSync.add({
              'phoneNumber': phoneNumber,
              'name': contact.name,
            });
          }
        }
      }

      if (contactsToSync.isEmpty) {
        _isLoading = false;
        notifyListeners();
        return true;
      }

      // Send to server
      final response = await http.post(
        Uri.parse('$_baseUrl/contacts/sync'),
        headers: authService.authHeaders,
        body: jsonEncode({'contacts': contactsToSync}),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final foundContacts = (data['foundContacts'] as List)
            .map((contact) => Contact.fromJson(contact))
            .toList();

        _contacts.clear();
        _registeredContacts.clear();
        
        for (final contact in foundContacts) {
          _contacts.add(contact);
          if (contact.isRegistered) {
            _registeredContacts.add(contact);
          }
        }

        _isLoading = false;
        notifyListeners();
        return true;
      } else {
        final errorData = jsonDecode(response.body);
        _error = errorData['error'] ?? 'Failed to sync contacts';
        _isLoading = false;
        notifyListeners();
        return false;
      }
    } catch (e) {
      debugPrint('Sync contacts error: $e');
      _error = 'Network error: ${e.toString()}';
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  // Get user's contacts from server
  Future<List<Contact>> getContacts(AuthService authService) async {
    try {
      _isLoading = true;
      _error = null;
      notifyListeners();

      final response = await http.get(
        Uri.parse('$_baseUrl/contacts'),
        headers: authService.authHeaders,
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final contacts = (data['contacts'] as List)
            .map((contact) => Contact.fromJson(contact))
            .toList();

        _contacts.clear();
        _registeredContacts.clear();
        
        for (final contact in contacts) {
          _contacts.add(contact);
          if (contact.isRegistered) {
            _registeredContacts.add(contact);
          }
        }

        _isLoading = false;
        notifyListeners();
        return contacts;
      } else {
        final errorData = jsonDecode(response.body);
        _error = errorData['error'] ?? 'Failed to load contacts';
        _isLoading = false;
        notifyListeners();
        return [];
      }
    } catch (e) {
      debugPrint('Get contacts error: $e');
      _error = 'Network error: ${e.toString()}';
      _isLoading = false;
      notifyListeners();
      return [];
    }
  }

  // Search for contact by phone number
  Future<ContactSearchResult?> searchContact(String phoneNumber, AuthService authService) async {
    try {
      final response = await http.post(
        Uri.parse('$_baseUrl/contacts/search'),
        headers: authService.authHeaders,
        body: jsonEncode({'phoneNumber': phoneNumber}),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return ContactSearchResult.fromJson(data);
      } else {
        final errorData = jsonDecode(response.body);
        _error = errorData['error'] ?? 'Search failed';
        notifyListeners();
        return null;
      }
    } catch (e) {
      debugPrint('Search contact error: $e');
      _error = 'Network error: ${e.toString()}';
      notifyListeners();
      return null;
    }
  }

  // Add contact manually
  Future<bool> addContact(String phoneNumber, String? name, AuthService authService) async {
    try {
      _isLoading = true;
      _error = null;
      notifyListeners();

      final response = await http.post(
        Uri.parse('$_baseUrl/contacts/add'),
        headers: authService.authHeaders,
        body: jsonEncode({
          'phoneNumber': phoneNumber,
          'name': name,
        }),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final contact = Contact.fromJson(data['contact']);
        
        _contacts.add(contact);
        if (contact.isRegistered) {
          _registeredContacts.add(contact);
        }

        _isLoading = false;
        notifyListeners();
        return true;
      } else {
        final errorData = jsonDecode(response.body);
        _error = errorData['error'] ?? 'Failed to add contact';
        _isLoading = false;
        notifyListeners();
        return false;
      }
    } catch (e) {
      debugPrint('Add contact error: $e');
      _error = 'Network error: ${e.toString()}';
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  // Remove contact
  Future<bool> removeContact(String contactId, AuthService authService) async {
    try {
      _isLoading = true;
      _error = null;
      notifyListeners();

      final response = await http.delete(
        Uri.parse('$_baseUrl/contacts/$contactId'),
        headers: authService.authHeaders,
      );

      if (response.statusCode == 200) {
        _contacts.removeWhere((contact) => contact.id == contactId);
        _registeredContacts.removeWhere((contact) => contact.id == contactId);

        _isLoading = false;
        notifyListeners();
        return true;
      } else {
        final errorData = jsonDecode(response.body);
        _error = errorData['error'] ?? 'Failed to remove contact';
        _isLoading = false;
        notifyListeners();
        return false;
      }
    } catch (e) {
      debugPrint('Remove contact error: $e');
      _error = 'Network error: ${e.toString()}';
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  // Clear error
  void clearError() {
    _error = null;
    notifyListeners();
  }
}

// Device contact model
class DeviceContact {
  final String name;
  final List<String> phoneNumbers;

  DeviceContact({
    required this.name,
    required this.phoneNumbers,
  });
}

// Contact model
class Contact {
  final String id;
  final String? phoneNumber;
  final String? name;
  final String? userId;
  final bool isRegistered;
  final DateTime? lastSeen;
  final DateTime addedAt;

  Contact({
    required this.id,
    this.phoneNumber,
    this.name,
    this.userId,
    required this.isRegistered,
    this.lastSeen,
    required this.addedAt,
  });

  factory Contact.fromJson(Map<String, dynamic> json) {
    return Contact(
      id: json['id'] ?? '',
      phoneNumber: json['phoneNumber'],
      name: json['name'],
      userId: json['userId'],
      isRegistered: json['isRegistered'] ?? false,
      lastSeen: json['lastSeen'] != null ? DateTime.parse(json['lastSeen']) : null,
      addedAt: json['addedAt'] != null ? DateTime.parse(json['addedAt']) : DateTime.now(),
    );
  }
}

// Contact search result model
class ContactSearchResult {
  final bool found;
  final String? message;
  final ContactUser? user;

  ContactSearchResult({
    required this.found,
    this.message,
    this.user,
  });

  factory ContactSearchResult.fromJson(Map<String, dynamic> json) {
    return ContactSearchResult(
      found: json['found'] ?? false,
      message: json['message'],
      user: json['user'] != null ? ContactUser.fromJson(json['user']) : null,
    );
  }
}

// Contact user model
class ContactUser {
  final String id;
  final String phoneNumber;
  final DateTime? lastSeen;
  final bool isAlreadyContact;

  ContactUser({
    required this.id,
    required this.phoneNumber,
    this.lastSeen,
    required this.isAlreadyContact,
  });

  factory ContactUser.fromJson(Map<String, dynamic> json) {
    return ContactUser(
      id: json['id'],
      phoneNumber: json['phoneNumber'],
      lastSeen: json['lastSeen'] != null ? DateTime.parse(json['lastSeen']) : null,
      isAlreadyContact: json['isAlreadyContact'] ?? false,
    );
  }
}