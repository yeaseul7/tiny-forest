# 제작대 자물쇠 제작 기록

2026-12-05, 내장 image_gen 도구. 사용자 요청은 제작대 잠금 에셋 보완이다. 스타일 참고는 assets/ui/slot.png다. 생성 원본은 crafting_lock_source.png, 실제 원본 검수를 마친 게임용 PNG는 assets/ui/crafting_lock.png(14×17px)다.

후처리: 투명 여백 자르기, Nearest 축소, 8색 양자화(디더 없음), 알파 0/255 정리. 도형이나 원화를 코드로 만들지 않았다. 작은 크기의 고리·몸체·열쇠구멍과 기본/정수 확대 실행 화면을 별도로 확인한다.

## 최종 생성 프롬프트

Use case: stylized-concept. Create ONE production pixel-art PNG padlock icon for a cozy farming game's crafting recipe locked badge. The reference is only the warm wood UI color/style reference, not an edit target. Subject: a CLOSED antique brass padlock, front view, sturdy arched dark bronze shackle with clearly transparent open hole above a compact warm golden brass body. Subtle stepped corners, top-left cream gold highlight, amber middle face, darker ochre right edge and dark brown bottom edge, tiny dark keyhole with round head and short stem. Refined economical pixel clusters; crisp, readable and charming. Actual intended grid is 14 pixels wide by 16 pixels high: portray as a faithfully nearest-neighbor enlarged VERY LOW RESOLUTION 14x16 pixel-art sprite. No more than 8 warm brown/gold/cream colors, thin one-pixel dark brown outline, no black heavy contour, no gradients, no blur, no antialiasing. Single centered fully visible isolated padlock on REAL TRANSPARENT background. NO square backing plate, no shadow outside sprite, no text, no frame, no additional objects. Leave transparent margin around icon. This must look like a hand-authored tiny game sprite, not a detailed illustration or 3D object.
