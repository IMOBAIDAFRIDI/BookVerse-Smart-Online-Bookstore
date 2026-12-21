# MediaPipe Tasks (on-device camera mood): keep its classes, ignore build-time-only annotation APIs.
-keep class com.google.mediapipe.** { *; }
-keep class com.google.protobuf.** { *; }
-dontwarn javax.lang.model.**
-dontwarn autovalue.shaded.**
-dontwarn com.google.auto.value.**
-dontwarn com.google.mediapipe.proto.**
