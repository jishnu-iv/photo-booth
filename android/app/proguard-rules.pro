# MediaPipe's native code looks up these classes by name (JNI + protobuf
# reflection), so the release shrinker must not rename or remove them.
-keep class com.google.mediapipe.** { *; }
-keep class com.google.protobuf.** { *; }
-dontwarn com.google.mediapipe.**
-dontwarn com.google.protobuf.**

# MediaPipe logs through Flogger, which finds the calling class by walking
# the stack; renamed classes make it throw "no caller found on the stack".
-keep class com.google.common.flogger.** { *; }
-dontwarn com.google.common.flogger.**
