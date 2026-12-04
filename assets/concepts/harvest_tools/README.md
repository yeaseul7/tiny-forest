# 맨손 수확 아이콘 제작 기록

2026-12-05 사용자 요청에 따라 내장 image_gen으로 제작했다. 원본은 hand_source.png, 게임용 PNG는 assets/ui/harvest_hand.png(16×16px)다. 투명 여백 자르기·Nearest 축소·무디더 8색 양자화·알파 0/255·투명 캔버스 정렬만 수행했다. 원본과 축소본을 별도로 검수했다. 호미와 괭이는 기존 품목 PNG를 재사용한다.

## 최종 생성 프롬프트

Use case: stylized-concept. Asset type: one tiny 16x16 pixel-art BARE HAND icon for a warm cozy farming game's harvest-tool UI. A single friendly open human hand, palm facing viewer, four short gently curved fingers and a thumb clearly visible on left side, small wrist at bottom. Warm peach and cream skin, muted rosy shadows, warm dark brown thin one-pixel contour, top-left highlight. No sleeve except tiny cream cuff at wrist if necessary. Icon means harvesting crops with bare hands. Readable clean silhouette, economical chunky pixel clusters, limited palette about 8 colors. Portray a faithfully nearest-neighbor enlarged VERY LOW RESOLUTION 16x16 sprite, crisp square pixels, no smooth gradients, no antialiasing, no blur. Single centered isolated hand on REAL transparent background. No crop, no tool, no badge, no frame, no ground shadow, no text, no letters, no emoji font. Match hand-authored SNES cozy farm item icons, not a detailed illustration.
