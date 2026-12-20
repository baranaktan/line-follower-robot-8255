; 8255 ile cizgi izleyen robot

; 8255 adresleri (200H, A1 -> 8255 A0, A2 -> 8255 A1 bagli)
; PA cikis: PA0-PA1 = IN1-IN2 (sol), PA2-PA3 = IN3-IN4 (sag)
; PB giris: PB0 = LS, PB1 = MS, PB2 = RS (cizgi ustu = 1)
; PC cikis: PC0 = ENA (sol pwm), PC1 = ENB (sag pwm)
PORTA       EQU 200H
PORTB       EQU 202H
PORTC       EQU 204H
KONTROL     EQU 206H
KTRL_SOZ    EQU 82H             ; mod 0, PA cikis, PB giris, PC cikis

; yon bitleri, denemeyle bulundu: ileri icin IN2 = 1 ve IN3 = 1 olmali
; (IN1 + IN3 verince robot oldugu yerde donuyor)
SOL_ILERI   EQU 02H
SOL_GERI    EQU 01H
SAG_ILERI   EQU 04H
SAG_GERI    EQU 08H

KAYIP       EQU 80H             ; tabloda "cizgi yok" degeri
PWM_N       EQU 12              ; pwm periyodu 12 adim
TABAN       EQU 10              ; dis teker 10/12 adim acik
UMIN        EQU -2              ; ic teker en fazla 2 adim geri
UMAX        EQU 26              ; duzeltme siniri
KD          EQU 22              ; hata degisince eklenen karsi duzeltme katsayisi
TD_SURE     EQU 30              ; karsi duzeltme kac tur surecek
BOSLUK_SURE EQU 100             ; cizgi yokken en fazla kac tur duz gidilir
YAN_SURE    EQU 20              ; yandan kacirinca donmeden once duz gidilen tur
BEKLE       EQU 20              ; pwm adim gecikmesi (8086 saati 1.5 MHz, 1 tur ~3.5 ms)

STSG SEGMENT PARA STACK 'STACK'
        DW 32 DUP(?)
STSG ENDS

DTSG SEGMENT PARA 'DATA'
; sensor kodu (RS MS LS) -> hata, eksi: cizgi solda, arti: cizgi sagda
;               000    001  010  011  100  101  110  111
HATATAB DB      KAYIP, -2,  0,   -1,  2,   0,   1,   0
PTAB    DB      0, 2, 10, 12    ; |hata| = 0..3 icin donus miktari
HATA    DB      0
ONCEKI  DB      0               ; hatanin bir onceki degeri
DSAY    DB      255             ; hata degiseli kac tur oldu
KSAY    DW      0               ; cizgi kac turdur yok
TARAF   DB      1               ; cizgi en son hangi tarafta goruldu (+1 sag, -1 sol)
SONHATA DB      0               ; cizgi kaybolmadan onceki son hata
SOLD    DB      0               ; sol teker hizi (eksi = geri)
SAGD    DB      0               ; sag teker hizi
DTSG ENDS

CDSG SEGMENT PARA 'CODE'
        ASSUME CS:CDSG, DS:DTSG, SS:STSG

ANA PROC FAR
        PUSH DS
        XOR  AX, AX
        PUSH AX

        MOV  AX, DTSG
        MOV  DS, AX             ; DS'yi baslat

        ; 1. 8255 ayari
        MOV  DX, KONTROL
        MOV  AL, KTRL_SOZ
        OUT  DX, AL
        MOV  DX, PORTC
        XOR  AL, AL
        OUT  DX, AL             ; motorlar kapali baslasin

        ; 2. sensorleri oku
DONGU:
        MOV  DX, PORTB
        IN   AL, DX
        AND  AL, 07H            ; sadece LS, MS, RS
        MOV  AH, 0
        MOV  SI, AX
        MOV  AL, HATATAB[SI]    ; AL = hata
        CMP  AL, KAYIP
        JNE  GORDU

        ; 4. cizgi yok (3. adima hic girmeden burada karar veriliyor)
        ; ortadayken kaybolduysa bosluktur, duz devam
        ; kenardan kaybolduysa kisa sure duz git, sonra son gorulen tarafa don
        CMP  KSAY, 0FFFFH
        JE   K1
        INC  KSAY
K1:     MOV  CX, KSAY
        CMP  CX, BOSLUK_SURE
        JA   ARA_DON            ; cok uzun surdu, aramaya gec
        MOV  AL, SONHATA
        CMP  AL, 2
        JE   K2
        CMP  AL, -2
        JNE  DUZ_GIT            ; ortadan kayboldu, bosluk
K2:     CMP  CX, YAN_SURE       ; kenardan kayboldu
        JA   ARA_DON
DUZ_GIT:
        MOV  HATA, 0
        MOV  ONCEKI, 0
        MOV  DSAY, 255
        MOV  SOLD, TABAN
        MOV  SAGD, TABAN
        JMP  SUR
ARA_DON:
        MOV  AL, 3              ; cizgi sagda kaldi
        CMP  TARAF, 1
        JE   HESAP
        MOV  AL, -3             ; cizgi solda kaldi
        JMP  HESAP

GORDU:  MOV  KSAY, 0
        MOV  SONHATA, AL
        CMP  AL, 0
        JE   HESAP
        JG   T_SAG
        MOV  TARAF, -1
        JMP  HESAP
T_SAG:  MOV  TARAF, 1

        ; 3. yon ve hiz hesabi, U = PTAB[|hata|] + KD * (hata - onceki)
        ; sensorler teker hizasinda oldugu icin sadece hataya bakinca
        ; robot sallaniyor, hata yeni degistiyse karsi duzeltme ekleniyor
HESAP:  CMP  AL, HATA
        JE   AYNI
        MOV  AH, HATA
        MOV  ONCEKI, AH
        MOV  HATA, AL
        MOV  DSAY, 0            ; hata degisti, sayaci sifirla
        JMP  ORAN
AYNI:   CMP  DSAY, 255
        JE   ORAN
        INC  DSAY

ORAN:   MOV  AL, HATA
        CBW
        MOV  SI, AX
        CMP  SI, 0
        JGE  P1
        NEG  SI                 ; SI = |hata|
P1:     MOV  AL, PTAB[SI]
        XOR  AH, AH
        CMP  HATA, 0
        JGE  P2
        NEG  AX                 ; hata eksiyse donus de eksi
P2:     MOV  BX, AX             ; BX = U

        CMP  DSAY, TD_SURE
        JAE  SINIR              ; degisim eskiyse karsi duzeltme yok
        MOV  AL, HATA
        SUB  AL, ONCEKI
        MOV  CL, KD
        IMUL CL                 ; AX = KD * (hata - onceki)
        ADD  BX, AX

SINIR:  CMP  BX, UMAX
        JLE  S1
        MOV  BX, UMAX
S1:     CMP  BX, -UMAX
        JGE  S2
        MOV  BX, -UMAX

S2:     CMP  BX, 0              ; U >= 0 saga, U < 0 sola
        JL   SOLA
        MOV  SOLD, TABAN
        MOV  AX, TABAN
        SUB  AX, BX             ; ic teker = TABAN - U
        CMP  AX, UMIN
        JGE  S3
        MOV  AX, UMIN
S3:     MOV  SAGD, AL
        JMP  SUR
SOLA:   MOV  SAGD, TABAN
        MOV  AX, TABAN
        ADD  AX, BX             ; ic teker = TABAN + U
        CMP  AX, UMIN
        JGE  S4
        MOV  AX, UMIN
S4:     MOV  SOLD, AL

        ; 5. motorlar, once yon bitleri PA'ya sonra pwm PC'ye
SUR:    XOR  CL, CL             ; CL = PA'ya yazilacak yon
        MOV  AL, SOLD
        CMP  AL, 0
        JGE  Y1
        NEG  AL
        OR   CL, SOL_GERI
        JMP  Y2
Y1:     OR   CL, SOL_ILERI
Y2:     MOV  BH, AL             ; BH = sol hiz
        MOV  AL, SAGD
        CMP  AL, 0
        JGE  Y3
        NEG  AL
        OR   CL, SAG_GERI
        JMP  Y4
Y3:     OR   CL, SAG_ILERI
Y4:     MOV  BL, AL             ; BL = sag hiz
        MOV  AL, CL
        MOV  DX, PORTA
        OUT  DX, AL

        MOV  DX, PORTC
        XOR  AH, AH             ; AH = pwm adimi
PWM:    XOR  AL, AL
        CMP  AH, BH
        JAE  PA_
        OR   AL, 01H            ; ENA acik
PA_:    CMP  AH, BL
        JAE  PB_
        OR   AL, 02H            ; ENB acik
PB_:    OUT  DX, AL
        MOV  CX, BEKLE
GECIK:  LOOP GECIK
        INC  AH
        CMP  AH, PWM_N
        JB   PWM

        ; 6. basa don, sensorleri tekrar oku
        JMP  DONGU

ANA ENDP
CDSG ENDS
        END ANA
