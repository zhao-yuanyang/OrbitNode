package com.orbitnode.app.services

import android.view.HapticFeedbackConstants
import android.view.View

object HapticService {
    fun light(view: View?) {
        view?.performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK)
    }

    fun selection(view: View?) {
        view?.performHapticFeedback(HapticFeedbackConstants.KEYBOARD_TAP)
    }

    fun impact(view: View?) {
        view?.performHapticFeedback(HapticFeedbackConstants.VIRTUAL_KEY)
    }

    fun success(view: View?) {
        val code = if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.R) {
            HapticFeedbackConstants.CONFIRM
        } else {
            HapticFeedbackConstants.VIRTUAL_KEY
        }
        view?.performHapticFeedback(code)
    }

    fun error(view: View?) {
        val code = if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.R) {
            HapticFeedbackConstants.REJECT
        } else {
            HapticFeedbackConstants.LONG_PRESS
        }
        view?.performHapticFeedback(code)
    }
}
