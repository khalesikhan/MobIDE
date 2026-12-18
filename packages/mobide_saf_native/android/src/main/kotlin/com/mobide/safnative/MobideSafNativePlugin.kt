package com.mobide.safnative

import android.content.ContentResolver
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.DocumentsContract
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.RejectedExecutionException

class MobideSafNativePlugin : FlutterPlugin, MethodChannel.MethodCallHandler {

    private lateinit var channel: MethodChannel
    private lateinit var contentResolver: ContentResolver

    private var executor: ExecutorService? = null
    private val mainHandler = Handler(Looper.getMainLooper())

    @Volatile
    private var detached = false

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        detached = false
        contentResolver = binding.applicationContext.contentResolver
        executor = Executors.newSingleThreadExecutor()

        channel = MethodChannel(
            binding.binaryMessenger,
            "mobide_saf_native"
        )
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(
        call: MethodCall,
        result: MethodChannel.Result
    ) {
        when (call.method) {
            "createExclusiveDirectory" -> createExclusiveDirectory(call, result)
            else -> result.notImplemented()
        }
    }

    private fun createExclusiveDirectory(
        call: MethodCall,
        result: MethodChannel.Result
    ) {
        val parentUriValue = call.argument<String>("parentUri")
        val name = call.argument<String>("name")

        if (parentUriValue.isNullOrBlank() || name.isNullOrBlank() ||
            name.contains("/") || name.contains("\\")
        ) {
            result.error(
                "INVALID_ARGUMENT",
                "Invalid parent URI or directory name.",
                null
            )
            return
        }

        val activeExecutor = executor

        if (detached || activeExecutor == null) {
            result.error(
                "PLUGIN_DETACHED",
                "The native SAF plugin is not attached.",
                null
            )
            return
        }

        try {
            activeExecutor.execute {
                try {
                    val parentUri = Uri.parse(parentUriValue)
                    val parentMimeType = contentResolver.getType(parentUri)

                    if (parentMimeType != DocumentsContract.Document.MIME_TYPE_DIR) {
                        postError(
                            result,
                            "INVALID_PARENT",
                            "The destination is not a directory."
                        )
                        return@execute
                    }

                    val createdUri = DocumentsContract.createDocument(
                        contentResolver,
                        parentUri,
                        DocumentsContract.Document.MIME_TYPE_DIR,
                        name
                    )

                    if (createdUri == null) {
                        postError(
                            result,
                            "CREATE_FAILED",
                            "The storage provider did not create the directory."
                        )
                        return@execute
                    }

                    mainHandler.post {
                        if (!detached) {
                            result.success(createdUri.toString())
                        }
                    }
                } catch (exception: SecurityException) {
                    postError(
                        result,
                        "PERMISSION_DENIED",
                        exception.message ?: "Storage permission was denied."
                    )
                } catch (exception: IllegalArgumentException) {
                    postError(
                        result,
                        "INVALID_URI",
                        exception.message ?: "The supplied URI is invalid."
                    )
                } catch (exception: Exception) {
                    postError(
                        result,
                        "CREATE_FAILED",
                        exception.message ?: "Directory creation failed."
                    )
                }
            }
        } catch (exception: RejectedExecutionException) {
            postError(
                result,
                "PLUGIN_DETACHED",
                "The native SAF plugin is shutting down."
            )
        }
    }

    private fun postError(
        result: MethodChannel.Result,
        code: String,
        message: String
    ) {
        mainHandler.post {
            if (!detached) {
                result.error(code, message, null)
            }
        }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        detached = true
        channel.setMethodCallHandler(null)

        executor?.shutdownNow()
        executor = null
    }
}
