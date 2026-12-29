# Example web widgets

Each folder is a complete [web widget](../docs/web-widgets.md). To use one, add a **Web Widget** to a page, click **Add folder …** and choose the folder. Glasdeck copies it; **Show in Finder** opens the copy, which is the one to edit.

## service-status

Shows whether your servers answer. List them in `manifest.json`, and every host under `permissions.hosts` as well (20 at most):

```json
"services": [
  { "name": "Cloud", "url": "https://cloud.example.com/health", "page": "https://cloud.example.com" }
],
"permissions": {
  "hosts": ["cloud.example.com"],
  "links": true
}
```

A tap on a service opens its `page`, or its `url` if there is none. Without `links`, a tap does nothing.

| Color | Answer |
|---|---|
| green | any status below 400, or 401 from a login in front of the service |
| warning color | any other status, or no answer, twice in a row |
| ring | 403 (such as a service behind a VPN), or a host missing under `permissions.hosts` |

If a service has an address for health checks, use that one as `url`; a start page can work while the service behind it does not.
