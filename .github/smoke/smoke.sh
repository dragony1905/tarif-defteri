#!/bin/bash
# Emülatörde Tarif Defteri'ni kurar, ekranları açar, yazı kutularına yazar, kaydeder;
# ekran görüntüsü, arayüz dökümü ve çökme kaydı toplar.
set -u
OUT=smoke-out; mkdir -p $OUT
adb root || true; sleep 4; adb wait-for-device
adb install -r -g app/build/outputs/apk/debug/app-debug.apk 2>&1 | tee $OUT/install.txt
adb logcat -c
P=com.dragony.tarifdefteri
log() { echo "$*" | tee -a $OUT/steps.txt; }
shot() { sleep "$2"; adb exec-out screencap -p > $OUT/$1.png; }
dump() { adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1; adb exec-out cat /sdcard/ui.xml > $OUT/ui.xml; }
# tap the center of the first node matching an attribute (resource-id or text)
tap_attr() {
  dump
  local b
  b=$(python3 - "$1" "$2" <<'PY'
import re,sys,xml.etree.ElementTree as ET
attr,val=sys.argv[1],sys.argv[2]
try:
    root=ET.parse('smoke-out/ui.xml').getroot()
except Exception:
    sys.exit(0)
for n in root.iter('node'):
    v=n.get(attr,'')
    if v==val or (attr=='text' and v.strip()==val):
        m=re.findall(r'\d+',n.get('bounds',''))
        if len(m)==4:
            x1,y1,x2,y2=map(int,m); print((x1+x2)//2,(y1+y2)//2); break
PY
)
  if [ -n "$b" ]; then adb shell input tap $b; log "tap $1=$2 at $b"; else log "NOT FOUND $1=$2"; fi
}
tap_id() { tap_attr resource-id "$P:id/$1"; }
tap_text() { tap_attr text "$1"; }
text_of() { dump; python3 - "$P:id/$1" <<'PY'
import sys,xml.etree.ElementTree as ET
r=ET.parse('smoke-out/ui.xml').getroot()
for n in r.iter('node'):
    if n.get('resource-id')==sys.argv[1]: print(repr(n.get('text'))); break
PY
}
hide_kb() { if adb shell dumpsys input_method | grep -q "mInputShown=true"; then adb shell input keyevent 4; sleep 1; log "keyboard hidden"; fi; }
type_in() { tap_id "$1"; sleep 1; adb shell input text "$(echo "$2" | sed 's/ /%s/g')"; sleep 1; log "typed into $1 -> $(text_of $1)"; }
# several lines: "a|b|c" -> each line then Enter
type_lines() { tap_id "$1"; sleep 1; IFS='|' read -ra L <<< "$2"; for x in "${L[@]}"; do adb shell input text "$(echo "$x" | sed 's/ /%s/g')"; adb shell input keyevent 66; done; sleep 1; log "lines into $1 -> $(text_of $1)"; }
find_id() { for k in 1 2 3 4 5 6; do if exists_id "$1"; then return 0; fi; adb shell input swipe 160 500 160 250 400; sleep 1; done; return 1; }
exists_id() { dump; grep -q "resource-id=\"$P:id/$1\"" smoke-out/ui.xml; }
swipe_up() { adb shell input swipe 160 560 160 120 300; }
swipe_down() { adb shell input swipe 160 120 160 560 300; }


pass=0
for mode in no yes; do
  pass=$((pass+1))
  adb shell pm clear $P >> $OUT/steps.txt 2>&1
  if [ $mode = yes ]; then adb shell cmd locale set-app-locales $P --locales tr >> $OUT/steps.txt 2>&1; fi
  adb shell cmd uimode night $mode; sleep 2
  adb shell am start -W -n $P/.ui.MainActivity >> $OUT/steps.txt 2>&1
  shot main-$mode 5
  swipe_up; shot main2-$mode 2; swipe_down; swipe_down; sleep 1
  # search
  type_in tarif_search "merc"
  hide_kb; shot search-$mode 2
  tap_id tarif_search_clear; sleep 1; hide_kb
  # sort sheet
  tap_id tarif_main_sort; shot sort-$mode 2; adb shell input keyevent 4; sleep 1
  # heart on a card
  tap_id tarif_card_fav; sleep 1; shot fav-$mode 1
  # open the first recipe
  tap_id tarif_card_title; shot detail-$mode 3
  tap_id tarif_detail_servings; shot servings-dialog-$mode 2
  adb shell input keyevent 67; adb shell input keyevent 67; adb shell input text 8; sleep 1
  log "servings typed: $(text_of tarif_dlg_number_input)"
  tap_id tarif_dlg_ok; sleep 2; shot detail-8-$mode 1
  swipe_up; shot detail2-$mode 2; swipe_up; shot detail3-$mode 2
  find_id tarif_detail_shop || { cp smoke-out/ui.xml smoke-out/detail-dump-$mode.xml; adb shell input swipe 160 250 160 500 400; sleep 1; adb shell input swipe 160 250 160 500 400; sleep 1; }
  if [ $mode = yes ]; then tap_attr content-desc "Alışveriş listesine aktar"; else tap_attr content-desc "Add to shopping list"; fi
  tap_id tarif_detail_shop; shot shop-$mode 2
  tap_id tarif_shop_copy; sleep 2; shot shop-copied-$mode 1
  log "clipboard check skipped"
  # cook mode
  tap_id tarif_detail_cook; shot cook0-$mode 3
  tap_id tarif_cook_next; shot cook1-$mode 2
  tap_id tarif_cook_next; shot cook2-$mode 2
  if exists_id tarif_cook_timer; then tap_id tarif_cook_timer; shot cook-timer-$mode 3; fi
  tap_id tarif_cook_next; shot cook3-$mode 2
  tap_id tarif_cook_ingredients; shot cook-ingr-$mode 2; adb shell input keyevent 4; sleep 1
  tap_id tarif_cook_close; sleep 2
  adb shell input keyevent 4; sleep 2
  # new recipe by typing
  adb shell am start -W -n $P/.ui.EditRecipeActivity >> $OUT/steps.txt 2>&1; sleep 3
  shot edit-new-$mode 1
  type_in tarif_edit_title "Test Pankek"
  hide_kb
  find_id tarif_edit_servings; shot edit-numbers-$mode 1
  type_in tarif_edit_servings "2"
  hide_kb
  type_in tarif_edit_prep "10"
  hide_kb
  type_in tarif_edit_cook "15"
  hide_kb
  shot edit-top-$mode 1
  find_id tarif_edit_ingredients
  type_lines tarif_edit_ingredients "2 su bardagi un|1 adet yumurta|500 g sut|Tuz"
  hide_kb; shot edit-ingr-$mode 1
  find_id tarif_edit_steps
  type_lines tarif_edit_steps "Hepsini karistir|Tavada 5 dakika pisir"
  hide_kb
  find_id tarif_edit_notes
  type_in tarif_edit_notes "Not deneme"
  hide_kb; shot edit-steps-$mode 1
  swipe_down; swipe_down; swipe_down; swipe_down; sleep 1
  tap_id tarif_edit_save; shot saved-detail-$mode 3
  tap_id tarif_detail_servings; sleep 2
  adb shell input keyevent 67; adb shell input keyevent 67; adb shell input text 6; tap_id tarif_dlg_ok; sleep 2
  shot saved-detail-6-$mode 1
  adb shell input keyevent 4; sleep 2
  shot main-after-$mode 2
  # settings
  adb shell am start -W -n $P/.ui.SettingsActivity >> $OUT/steps.txt 2>&1
  shot settings-$mode 4
  swipe_up; shot settings2-$mode 2; swipe_up; shot settings3-$mode 2; swipe_up; shot settings4-$mode 2
  adb shell am force-stop $P; sleep 2
done
adb logcat -d -b crash > $OUT/crash.txt
adb logcat -d '*:E' > $OUT/errors.txt
adb logcat -d > $OUT/full.txt
echo "--- crash buffer ---"; head -150 $OUT/crash.txt
grep -iE "tarifdefteri|AndroidRuntime|FATAL" $OUT/full.txt | head -80
cat $OUT/steps.txt | grep -E "typed|lines|servings|NOT FOUND|tap"
