// Firebase 프로젝트 설정 — 푸시 전달(FCM)에만 쓴다 (D-037). 콘솔 → 프로젝트 설정 → 내 앱(Android, kr.gymvia.app).
// 이 값들은 비밀이 아닌 공개 식별자다 (서비스 계정 키는 절대 여기 두지 않는다 — 서버 push 액션의 암호화 파라미터).
// 프로젝트 gymvia-9f4a4 (2026-12-22 생성), 앱 짐비아 Android (kr.gymvia.app). 비우면 푸시 없이 앱 안 알림함만 쓴다.
import 'package:firebase_core/firebase_core.dart';

const _apiKey = 'AIzaSyAeIq4q1vW48-T5aCiHyzEfQlT0zRBGxBs';
const _appId = '1:1084002371909:android:7a8b5bcfe87e95510ad62c';
const _senderId = '1084002371909';
const _projectId = 'gymvia-9f4a4';

FirebaseOptions? get firebaseOptions =>
    _apiKey.isEmpty || _appId.isEmpty ? null : const FirebaseOptions(apiKey: _apiKey, appId: _appId, messagingSenderId: _senderId, projectId: _projectId);
