# 계절 아이콘 제작 기록

2026-12-05 사용자 요청에 따라 내장 image_gen으로 각각 제작했다. 게임용 PNG는 assets/ui/seasons/의 16×16px 네 파일이다. 생성 원본은 각 *_source.png이며, 투명 여백 자르기·Nearest 축소·12색 양자화·알파 0/255·투명 캔버스 정렬만 수행했다. 원본과 축소본을 따로 검수했다.

봄: 벚꽃, 여름: 해, 가을: 단풍잎, 겨울: 눈송이. 좌상단 광원과 따뜻한 갈색 외곽을 공유한다.

## 최종 생성 프롬프트

### spring

Use case: stylized-concept. Asset type: one tiny 16x16 pixel-art season icon for a warm cozy farming game's parchment/wood UI. Single centered isolated symbol, transparent background, square composition, no text, no badge, no border frame, no scene, no ground shadow. Hand-authored SNES-style pixel clusters with a thin warm dark-brown contour and top-left highlight, limited palette (about 8 colors). Portray a faithfully NEAREST-NEIGHBOR enlarged 16x16 sprite, with chunky crisp square pixels, absolutely no antialiasing, no smooth gradients, no blur, no excessive detail; readable as a 16px game icon. Leave a small transparent margin. A single pink cherry blossom with five rounded petals, golden yellow center and one small fresh green leaf; spring.

### summer

Use case: stylized-concept. Asset type: one tiny 16x16 pixel-art season icon for a warm cozy farming game's parchment/wood UI. Single centered isolated symbol, transparent background, square composition, no text, no badge, no border frame, no scene, no ground shadow. Hand-authored SNES-style pixel clusters with a thin warm dark-brown contour and top-left highlight, limited palette (about 8 colors). Portray a faithfully NEAREST-NEIGHBOR enlarged 16x16 sprite, with chunky crisp square pixels, absolutely no antialiasing, no smooth gradients, no blur, no excessive detail; readable as a 16px game icon. Leave a small transparent margin. A cheerful round golden yellow sun with a warm amber center and eight short evenly spaced golden rays; summer. No face.

### autumn

Use case: stylized-concept. Asset type: one tiny 16x16 pixel-art season icon for a warm cozy farming game's parchment/wood UI. Single centered isolated symbol, transparent background, square composition, no text, no badge, no border frame, no scene, no ground shadow. Hand-authored SNES-style pixel clusters with a thin warm dark-brown contour and top-left highlight, limited palette (about 8 colors). Portray a faithfully NEAREST-NEIGHBOR enlarged 16x16 sprite, with chunky crisp square pixels, absolutely no antialiasing, no smooth gradients, no blur, no excessive detail; readable as a 16px game icon. Leave a small transparent margin. A single broad orange-red maple leaf with warm amber highlights, a dark ochre center vein and short brown stem, tilted slightly diagonally; autumn.

### winter

Use case: stylized-concept. Asset type: one tiny 16x16 pixel-art season icon for a warm cozy farming game's parchment/wood UI. Single centered isolated symbol, transparent background, square composition, no text, no badge, no border frame, no scene, no ground shadow. Hand-authored SNES-style pixel clusters with a thin warm dark-brown contour and top-left highlight, limited palette (about 8 colors). Portray a faithfully NEAREST-NEIGHBOR enlarged 16x16 sprite, with chunky crisp square pixels, absolutely no antialiasing, no smooth gradients, no blur, no excessive detail; readable as a 16px game icon. Leave a small transparent margin. A single icy pale blue six-armed snowflake, clear symmetrical branches with medium blue edges and a light cream icy highlight; winter. Keep its shape thick enough to read on warm parchment.
