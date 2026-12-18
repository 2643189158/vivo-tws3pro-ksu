#include <android/log.h>
#include <dobby.h>
#include <jni.h>
#include <lsplant.hpp>
#include <atomic>
#include <chrono>
#include <cstring>
#include <fstream>
#include <memory>
#include <string>
#include <thread>
#include "art_symbol_resolver.hpp"

namespace {
constexpr auto tag = "VivoTwsKsu";
JavaVM* vm = nullptr;
std::unique_ptr<ArtSymbolResolver> art;
std::atomic_bool started{false};
void log(const char* message, int level=ANDROID_LOG_INFO) {
    __android_log_write(level, tag, message);
}
bool check(JNIEnv* env, const char* where) {
    if (!env->ExceptionCheck()) return true;
    log(where, ANDROID_LOG_ERROR);
    env->ExceptionDescribe();
    env->ExceptionClear();
    return false;
}
jobject hook(JNIEnv* env, jclass, jobject method, jobject context, jobject callback) {
    return lsplant::Hook(env, method, context, callback);
}
jboolean unhook(JNIEnv* env, jclass, jobject method) {
    return lsplant::UnHook(env, method);
}
jboolean deopt(JNIEnv* env, jclass, jobject method) {
    return lsplant::Deoptimize(env, method);
}
bool init(JNIEnv* env) {
    art = std::make_unique<ArtSymbolResolver>();
    if (!art->ready()) { log("Cannot resolve ART", ANDROID_LOG_ERROR); return false; }
    lsplant::InitInfo info;
    info.inline_hooker = [](void* target, void* replacement) -> void* {
        dobby_dummy_func_t backup = nullptr;
        if (DobbyHook(target, reinterpret_cast<dobby_dummy_func_t>(replacement), &backup) != 0) return nullptr;
        return reinterpret_cast<void*>(backup);
    };
    info.inline_unhooker = [](void* target) { return DobbyDestroy(target) == 0; };
    info.art_symbol_resolver = [](std::string_view n) { return art->resolve(n); };
    info.art_symbol_prefix_resolver = [](std::string_view n) { return art->resolve_prefix(n); };
    info.generated_class_name = "VivoTwsHook_";
    info.generated_source_name = "VivoTwsKsu";
    if (!lsplant::Init(env, info)) { log("ART engine initialization failed", ANDROID_LOG_ERROR); return false; }
    log("Independent ART engine initialized");
    return true;
}
void worker() {
    JNIEnv* env = nullptr;
    if (vm->AttachCurrentThread(&env, nullptr) != JNI_OK) return;
    // Load only into the two supported packages, using their normal app runtime.
    jclass activityThread = env->FindClass("android/app/ActivityThread");
    if (!check(env, "ActivityThread unavailable") || !activityThread) { vm->DetachCurrentThread(); return; }
    jmethodID currentApp = env->GetStaticMethodID(activityThread, "currentApplication", "()Landroid/app/Application;");
    jobject app = nullptr;
    for (int i=0; i<100 && !app; ++i) {
        app = env->CallStaticObjectMethod(activityThread, currentApp);
        check(env, "currentApplication");
        if (!app) std::this_thread::sleep_for(std::chrono::milliseconds(100));
    }
    if (!app) { log("Application not ready", ANDROID_LOG_ERROR); vm->DetachCurrentThread(); return; }
    jclass context = env->FindClass("android/content/Context");
    auto packageName = env->GetMethodID(context, "getPackageName", "()Ljava/lang/String;");
    auto getLoader = env->GetMethodID(context, "getClassLoader", "()Ljava/lang/ClassLoader;");
    auto name = static_cast<jstring>(env->CallObjectMethod(app, packageName));
    const char* n = env->GetStringUTFChars(name, nullptr);
    bool target = !strcmp(n, "com.oplus.melody") || !strcmp(n, "com.oplus.wirelesssettings") || !strcmp(n, "com.android.bluetooth");
    env->ReleaseStringUTFChars(name, n);
    if (!target) { vm->DetachCurrentThread(); return; }
    if (!init(env)) { vm->DetachCurrentThread(); return; }
    // Files are placed in the target's private cache by the root service before injection.
    jclass loaderClass = env->FindClass("dalvik/system/DexClassLoader");
    auto ctor = env->GetMethodID(loaderClass, "<init>", "(Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;Ljava/lang/ClassLoader;)V");
    auto getCacheDir = env->GetMethodID(context, "getCacheDir", "()Ljava/io/File;");
    jobject cacheDir = env->CallObjectMethod(app, getCacheDir);
    jclass file = env->FindClass("java/io/File");
    auto absPath = env->GetMethodID(file, "getAbsolutePath", "()Ljava/lang/String;");
    auto cache = static_cast<jstring>(env->CallObjectMethod(cacheDir, absPath));
    const char* c = env->GetStringUTFChars(cache, nullptr);
    std::string dir(c); env->ReleaseStringUTFChars(cache, c);
    std::string dex = dir + "/vivotws-ksu/bootstrap.dex";
    std::string libs = dir + "/vivotws-ksu/lib";
    jobject host = env->CallObjectMethod(app, getLoader);
    jclass cl = env->FindClass("java/lang/ClassLoader");
    auto getParent = env->GetMethodID(cl, "getParent", "()Ljava/lang/ClassLoader;");
    jobject parent = env->CallObjectMethod(host, getParent);
    jobject loader = env->NewObject(loaderClass, ctor, env->NewStringUTF(dex.c_str()), cache, env->NewStringUTF(libs.c_str()), parent);
    if (!check(env, "DexClassLoader") || !loader) { vm->DetachCurrentThread(); return; }
    // Keep the loader alive while native callbacks are installed.
    env->NewGlobalRef(loader);
    auto load = env->GetMethodID(cl, "loadClass", "(Ljava/lang/String;)Ljava/lang/Class;");
    auto bridge = static_cast<jclass>(env->CallObjectMethod(loader, load, env->NewStringUTF("org.local.vivotws.ksu.HookRuntime")));
    if (!check(env, "HookRuntime") || !bridge) { vm->DetachCurrentThread(); return; }
    JNINativeMethod methods[] = {
      {const_cast<char*>("nativeHook"), const_cast<char*>("(Ljava/lang/reflect/Executable;Ljava/lang/Object;Ljava/lang/reflect/Method;)Ljava/lang/reflect/Method;"), reinterpret_cast<void*>(hook)},
      {const_cast<char*>("nativeUnhook"), const_cast<char*>("(Ljava/lang/reflect/Executable;)Z"), reinterpret_cast<void*>(unhook)},
      {const_cast<char*>("nativeDeoptimize"), const_cast<char*>("(Ljava/lang/reflect/Executable;)Z"), reinterpret_cast<void*>(deopt)}
    };
    if (env->RegisterNatives(bridge, methods, 3) != JNI_OK) { check(env, "RegisterNatives"); vm->DetachCurrentThread(); return; }
    auto start = env->GetStaticMethodID(bridge, "start", "(Landroid/app/Application;)V");
    if (start) env->CallStaticVoidMethod(bridge, start, app);
    check(env, "HookRuntime.start");
    vm->DetachCurrentThread();
}
}
extern "C" JNIEXPORT jint JNICALL JNI_OnLoad(JavaVM* javaVm, void*) {
    vm = javaVm;
    if (!started.exchange(true)) std::thread(worker).detach();
    return JNI_VERSION_1_6;
}
