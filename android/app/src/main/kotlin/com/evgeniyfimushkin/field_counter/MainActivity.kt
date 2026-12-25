package com.evgeniyfimushkin.field_counter

import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.content.pm.Signature
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class UpdatesProvider : FileProvider()

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "field_counter/updates")
            .setMethodCallHandler { call, result ->
                if (call.method != "install") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val path = call.argument<String>("path").orEmpty()
                val version = call.argument<String>("version").orEmpty()
                Thread {
                    val file = runCatching { verifiedApk(path, version) }.getOrNull()
                    runOnUiThread {
                        if (file == null || isFinishing || isDestroyed) {
                            result.error("invalid", "Package signature, ID or version mismatch", null)
                        } else {
                            try {
                                result.success(openInstaller(file))
                            } catch (_: Exception) {
                                result.error("installer", "Installer unavailable", null)
                            }
                        }
                    }
                }.start()
            }
    }

    @Suppress("DEPRECATION")
    private fun verifiedApk(path: String, version: String): File {
        val file = File(path).canonicalFile
        require(file.parentFile == File(cacheDir, "updates").canonicalFile)
        require(file.isFile && file.name.matches(Regex("[0-9a-f]{64}[.]apk")))
        val modern = Build.VERSION.SDK_INT >= Build.VERSION_CODES.P
        val flags = if (modern) PackageManager.GET_SIGNING_CERTIFICATES else PackageManager.GET_SIGNATURES
        val installed = packageManager.getPackageInfo(packageName, flags)
        val candidate = requireNotNull(packageManager.getPackageArchiveInfo(file.path, flags))
        require(candidate.packageName == packageName && candidate.versionName == version)
        fun PackageInfo.buildNumber() = if (modern) longVersionCode else versionCode.toLong()
        fun PackageInfo.signers(): Set<Signature> {
            val certs = if (modern) signingInfo?.apkContentsSigners else signatures
            return requireNotNull(certs).toSet()
        }
        require(candidate.buildNumber() > installed.buildNumber())
        val current = installed.signers()
        require(current.isNotEmpty() && candidate.signers() == current)
        return file
    }

    // No silent install. Returning from Settings requires a new explicit tap.
    private fun openInstaller(file: File): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && !packageManager.canRequestPackageInstalls()) {
            startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$packageName")))
            return false
        }
        val uri = FileProvider.getUriForFile(this, "$packageName.updates", file)
        startActivity(Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "application/vnd.android.package-archive")
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        })
        return true
    }
}
