# SPDX-License-Identifier: AGPL-3.0-or-later
# #4460 (E09) -- the update's rules: the manifest judged against the board, the update's states and the boot's health.
idf_component_register(SRCS "update_manifest.c" "update_controller.c" "boot_health.c" INCLUDE_DIRS "." REQUIRES json)
