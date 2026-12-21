// Firebase 프로젝트 설정 — 푸시 전달(FCM)에만 쓴다 (D-037). 콘솔 → 프로젝트 설정 → 내 앱(Android, kr.gymvia.app).
// 이 값들은 비밀이 아닌 공개 식별자다 (서비스 계정 키는 절대 여기 두지 않는다 — 서버 push 액션의 암호화 파라미터).
// 비어 있으면 푸시를 쓰지 않고 앱 안 알림함만 쓴다.
import 'package:firebase_core/firebase_core.dart';

const _apiKey = '';
const _appId = '';
const _senderId = '';
const _projectId = '';

FirebaseOptions? get firebaseOptions =>
    _apiKey.isEmpty || _appId.isEmpty ? null : const FirebaseOptions(apiKey: _apiKey, appId: _appId, messagingSenderId: _senderId, projectId: _projectId);
