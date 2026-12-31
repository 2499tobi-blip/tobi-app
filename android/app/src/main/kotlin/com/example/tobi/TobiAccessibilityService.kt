package com.example.tobi

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.GestureDescription
import android.graphics.Path
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo

class TobiAccessibilityService : AccessibilityService() {
    companion object {
        @Volatile
        var instance: TobiAccessibilityService? = null
    }

    override fun onServiceConnected() {
        super.onServiceConnected()
        instance = this
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        // Passive observation on demand when readVisibleScreenText is called.
    }

    override fun onInterrupt() {}

    override fun onDestroy() {
        if (instance === this) {
            instance = null
        }
        super.onDestroy()
    }

    fun readVisibleScreenText(): String {
        val root = rootInActiveWindow ?: return ""
        val lines = LinkedHashSet<String>()
        collectNodeText(root, lines, depth = 0)
        return lines.joinToString("\n").take(5000)
    }

    private fun collectNodeText(
        node: AccessibilityNodeInfo?,
        out: MutableSet<String>,
        depth: Int
    ) {
        if (node == null || depth > 14 || out.size > 160) return
        val txt = node.text?.toString()?.trim()
        val desc = node.contentDescription?.toString()?.trim()
        if (!txt.isNullOrEmpty()) out.add(txt)
        if (!desc.isNullOrEmpty()) out.add(desc)
        for (i in 0 until node.childCount) {
            collectNodeText(node.getChild(i), out, depth + 1)
        }
    }

    fun executeCommand(command: String): Pair<Boolean, String> {
        return when (command) {
            "open_notifications" -> {
                val ok = performGlobalAction(GLOBAL_ACTION_NOTIFICATIONS)
                Pair(ok, if (ok) "تم إنزال شريط الإشعارات والستارة." else "تعذر فتح الإشعارات.")
            }
            "back" -> {
                val ok = performGlobalAction(GLOBAL_ACTION_BACK)
                Pair(ok, if (ok) "تم الرجوع للخلف." else "تعذر الرجوع.")
            }
            "home" -> {
                val ok = performGlobalAction(GLOBAL_ACTION_HOME)
                Pair(ok, if (ok) "تم الانتقال للشاشة الرئيسية." else "تعذر الانتقال.")
            }
            "recents" -> {
                val ok = performGlobalAction(GLOBAL_ACTION_RECENTS)
                Pair(ok, if (ok) "تم عرض التطبيقات المفتوحة." else "تعذر العرض.")
            }
            "scroll_down" -> {
                val ok = performScrollSwipe(forward = true)
                Pair(ok, if (ok) "تم التمرير للأسفل في الشاشة." else "تعذر التمرير للأسفل.")
            }
            "scroll_up" -> {
                val ok = performScrollSwipe(forward = false)
                Pair(ok, if (ok) "تم التمرير للأعلى في الشاشة." else "تعذر التمرير للأعلى.")
            }
            else -> Pair(false, "أمر غير معروف: $command")
        }
    }

    private fun performScrollSwipe(forward: Boolean): Boolean {
        val metrics = resources.displayMetrics
        val cx = metrics.widthPixels * 0.5f
        val startY = metrics.heightPixels * if (forward) 0.72f else 0.28f
        val endY = metrics.heightPixels * if (forward) 0.28f else 0.72f
        val path = Path().apply {
            moveTo(cx, startY)
            lineTo(cx, endY)
        }
        val gesture = GestureDescription.Builder()
            .addStroke(GestureDescription.StrokeDescription(path, 0L, 340L))
            .build()
        return dispatchGesture(gesture, null, null)
    }
}
