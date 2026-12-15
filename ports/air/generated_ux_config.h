/* Auto-generated from game.toml by tools/mobile/sync_mobile_config.py — DO NOT EDIT BY HAND. */
#ifndef GP_GENERATED_UX_CONFIG_H
#define GP_GENERATED_UX_CONFIG_H 1

#define GP_UX_SHOW_QUICK_BAR_DEFAULT 1
#define GP_UX_SWIPE_LEFT_ACTION      5
#define GP_UX_SWIPE_RIGHT_ACTION     6
#define GP_UX_AUTO_KEY               "A"
#define GP_UX_SKIP_KEY               "Left Ctrl"
#define GP_UX_CONFIRM_KEY            "Return"
#define GP_UX_SAVE_KEY               "S"
#define GP_UX_LOAD_KEY               "L"
#define GP_UX_SETTINGS_KEY           "O"
#define GP_UX_RETURN_TITLE_KEY       "T"

#define GP_CAP_HAS_MOBILE_LAUNCHER   1
#define GP_CAP_DIALOGUE_FONT_SCALE   1
#define GP_CAP_GDI_DIALOGUE_SCALE    0
#define GP_CAP_GDI_DIALOGUE_MIN_PX   16
#define GP_CAP_GDI_DIALOGUE_MAX_PX   42
#define GP_CAP_URGENT_SAVE_FLUSH     1
#define GP_CAP_QA_AUTO               1
#define GP_CAP_QA_SKIP               1
#define GP_CAP_QA_CONFIRM            1
#define GP_CAP_QA_CONTEXT_MENU       1
#define GP_CAP_QA_SAVE               1
#define GP_CAP_QA_LOAD               1
#define GP_CAP_QA_SETTINGS           1
#define GP_CAP_QA_RETURN_TITLE       1
#define GP_CAP_QA_QUIT_GAME          1

#ifdef WIN32HLE_H
static inline void gp_apply_generated_ux_config(void)
{
    int sc = 0;
    hle_present_set_swipe_actions(GP_UX_SWIPE_LEFT_ACTION, GP_UX_SWIPE_RIGHT_ACTION);
    if ((sc = hle_present_scancode_from_name(GP_UX_AUTO_KEY)) > 0)
        hle_present_set_quick_scancode(HLE_QA_AUTO, sc);
    if ((sc = hle_present_scancode_from_name(GP_UX_SKIP_KEY)) > 0)
        hle_present_set_quick_scancode(HLE_QA_SKIP_TOGGLE, sc);
    if ((sc = hle_present_scancode_from_name(GP_UX_CONFIRM_KEY)) > 0)
        hle_present_set_quick_scancode(HLE_QA_CONFIRM, sc);
    if ((sc = hle_present_scancode_from_name(GP_UX_SAVE_KEY)) > 0)
        hle_present_set_quick_scancode(HLE_QA_SAVE, sc);
    if ((sc = hle_present_scancode_from_name(GP_UX_LOAD_KEY)) > 0)
        hle_present_set_quick_scancode(HLE_QA_LOAD, sc);
    if ((sc = hle_present_scancode_from_name(GP_UX_SETTINGS_KEY)) > 0)
        hle_present_set_quick_scancode(HLE_QA_SETTINGS, sc);
    if ((sc = hle_present_scancode_from_name(GP_UX_RETURN_TITLE_KEY)) > 0)
        hle_present_set_quick_scancode(HLE_QA_RETURN_TITLE, sc);

    hle_present_set_action_supported(HLE_QA_AUTO, GP_CAP_QA_AUTO);
    hle_present_set_action_supported(HLE_QA_SKIP_TOGGLE, GP_CAP_QA_SKIP);
    hle_present_set_action_supported(HLE_QA_CONFIRM, GP_CAP_QA_CONFIRM);
    hle_present_set_action_supported(HLE_QA_CONTEXT_MENU, GP_CAP_QA_CONTEXT_MENU);
    hle_present_set_action_supported(HLE_QA_SAVE, GP_CAP_QA_SAVE);
    hle_present_set_action_supported(HLE_QA_LOAD, GP_CAP_QA_LOAD);
    hle_present_set_action_supported(HLE_QA_SETTINGS, GP_CAP_QA_SETTINGS);
    hle_present_set_action_supported(HLE_QA_RETURN_TITLE, GP_CAP_QA_RETURN_TITLE);
    hle_present_set_action_supported(HLE_QA_QUIT_GAME, GP_CAP_QA_QUIT_GAME);

    if (GP_CAP_DIALOGUE_FONT_SCALE && GP_CAP_GDI_DIALOGUE_SCALE) {
        hle_gdi_enable_dialogue_scale(1, GP_CAP_GDI_DIALOGUE_MIN_PX, GP_CAP_GDI_DIALOGUE_MAX_PX);
    }
}
#endif /* WIN32HLE_H */

#endif /* GP_GENERATED_UX_CONFIG_H */
