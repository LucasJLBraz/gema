## flutter_local_notifications
-keep class com.dexterous.** { *; }

## Gson rules required by flutter_local_notifications scheduled notification persistence
# Gson uses generic type information stored in a class file when working with fields.
-keepattributes Signature
-keepattributes *Annotation*
-keepattributes EnclosingMethod
-keepattributes InnerClasses

# Gson specific classes
-dontwarn sun.misc.**

# Prevent R8/ProGuard from stripping interface information from TypeAdapter,
# TypeAdapterFactory, JsonSerializer, and JsonDeserializer instances.
-keep class * extends com.google.gson.TypeAdapter
-keep class * implements com.google.gson.TypeAdapterFactory
-keep class * implements com.google.gson.JsonSerializer
-keep class * implements com.google.gson.JsonDeserializer

# Prevent R8 from leaving Gson-serialized model fields always null.
-keepclassmembers,allowobfuscation class * {
  @com.google.gson.annotations.SerializedName <fields>;
}

# Retain generic signatures of TypeToken and its subclasses (R8 3.0+).
-keep,allowobfuscation,allowshrinking class com.google.gson.reflect.TypeToken
-keep,allowobfuscation,allowshrinking class * extends com.google.gson.reflect.TypeToken
