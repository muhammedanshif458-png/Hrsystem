# Staff chat unread API integration

The Staff Dashboard uses the authenticated department chat API for persistent
unread state. The authenticated staff identity is resolved by the backend from
the existing bearer token.

## Fetch unread count

- **Method:** `GET`
- **Endpoint:** `/api/staff/departments/:departmentKey/messages/unread-count`
- **Request body:** none
- **Response:**

```json
{
  "success": true,
  "data": {
    "unreadCount": 3
  }
}
```

## Mark messages read

- **Method:** `POST`
- **Endpoint:** `/api/staff/departments/:departmentKey/messages/read`
- **Request body:**

```json
{
  "messageIds": ["message_id_1", "message_id_2"]
}
```

- **Response:**

```json
{
  "success": true,
  "data": {
    "markedRead": 2,
    "unreadCount": 0
  }
}
```

The Flutter client also listens to the existing Socket.IO `new_message` and
`message_received` events and refreshes this backend unread count for incoming
HR/Admin messages in the authenticated staff member's department.
