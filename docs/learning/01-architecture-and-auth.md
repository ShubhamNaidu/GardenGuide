# 01 · App architecture and login (JWT)

## Why there's a backend at all
The app will call an AI model, and every call needs a secret **API key**. Anything shipped inside an APK or IPA can be extracted. So the app never talks to the AI directly:

```
Flutter app  ──HTTPS + JWT──►  FastAPI backend  ──API key──►  Claude API
```
The backend also holds the database, checks who you are, and later runs the agent loop and the MCP client.

## How login works
1. **Register / log in:** the app sends email + password to `POST /auth/register` or `/auth/login` ([routes.py](../../backend/app/auth/routes.py)).
2. The server stores only an **Argon2 hash** of the password ([security.py](../../backend/app/auth/security.py)). Argon2 is deliberately slow and salted, so a leaked database doesn't leak passwords.
3. The server returns two **JWTs** (JSON Web Tokens: signed JSON, not encrypted):
   - an **access token** (30 min), sent on every request as `Authorization: Bearer …`
   - a **refresh token** (30 days), used only to get a new pair.
   Each token has a `type` claim, so one can't be used in place of the other.
4. Protected endpoints declare `user: CurrentUser` ([deps.py](../../backend/app/auth/deps.py)). FastAPI checks the signature and expiry, loads the user, or returns 401.
5. **In the app**, a Dio interceptor ([api_client.dart](../../app/lib/core/network/api_client.dart)) attaches the access token. On a 401 it calls `/auth/refresh` once and retries the request. If that fails too, you're logged out.

Small security details worth noticing:
- Login returns the same error for "unknown email" and "wrong password", and still spends time hashing for unknown emails. Both stop attackers from finding out which emails are registered.
- `DELETE /me` exists because the App Store requires in-app account deletion.

## Where tokens live on the phone
`flutter_secure_storage` uses the platform's secure store:
| Android | iOS |
|---|---|
| Android Keystore-backed encrypted storage | Keychain |
| wiped when the app is uninstalled | **survives uninstall**, so the app wipes tokens on the first launch after an install ([token_storage.dart](../../app/lib/core/storage/token_storage.dart)) |

## App structure (Flutter)
- **Riverpod** holds state. `authControllerProvider` is the source of truth: loading → `null` (logged out) → `User` (logged in).
- **go_router** redirects based on that state ([router.dart](../../app/lib/app/router.dart)): not logged in → `/login`, logged in → `/home`.
- **Bottom bar:** Home · My Plants · (Camera button) · Catalog · Chat. It uses `StatefulShellRoute`, so each tab keeps its own navigation stack.
- **Platform feel:** Flutter's Material pages already use the iOS swipe-back transition on iPhones. Dialogs use `showAdaptiveDialog`, so they look native on each platform.

## How the phone reaches your PC during development
- **Android phone:** `adb reverse tcp:8000 tcp:8000` forwards the phone's `127.0.0.1:8000` to your PC. Plain HTTP is allowed only in **debug** builds (`android/app/src/debug/AndroidManifest.xml`).
- **iPhone:** there's no adb, so use your PC's LAN IP: `--dart-define=API_BASE_URL=http://<pc-ip>:8000`. iOS asks for "Local Network" permission, and `NSAllowsLocalNetworking` lets it use plain HTTP to local addresses only.
- **Production (Phase 10):** HTTPS only.

## Try it
- Open http://127.0.0.1:8000/docs, register, copy the `access_token`, click **Authorize**, then call `GET /me`.
- Paste a token into https://jwt.io to see what's inside. Notice the payload is readable: JWTs are *signed*, not *encrypted*, so never put secrets in them.
