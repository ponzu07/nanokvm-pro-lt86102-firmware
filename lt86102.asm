; LT86102UXC(HDMI分配チップ)のファームウェア
; 実機から読み出したものを逆アセンブルした。最初の版を組み立てると、元と1バイトも違わない。
; 名前と説明は、動作から推定して付けた。名前がf_やl_で始まるものは、まだ調べていない。
;
; 関数の番地は元のまま固定している。元の大きさに収まらない処理は、空いている0xeb00以降に置いて呼び出す(実機では未確認)。
; 状態と理由コードの意味は、rx_stageとrx_detectの説明にある。
;
; 実機で状態を読むには、/dev/i2c-0のアドレス0x38を使う。0xffに番地の上位バイトを書いてから、下位バイトを指定して読み書きする。
; 0xe0eeに1を書くとチップ内のCPUが止まり、RAM(0x0400〜0x0cff)を読める。0を書くと再開する。
; 止めるのは1回だけにする。繰り返すと状態が壊れ、パススルー先に映らなくなる。
; 直すには、/proc/lt6911_info/hdmi_powerに0、1の順に書いて電源を入れ直す。

tick          = 0x04c2   ; 起動からの時間(32bit、250us単位、上位バイトが先)
rx_state      = 0x04c7   ; 受信ポートごとの状態
rx_scdc       = 0x04cb   ; PCが書いたSCDCの設定(ビット1=HDMI2.0の高速モード)
tx_state      = 0x04d5   ; 出力ごとの状態
tx_source     = 0x04d7   ; 出力ごとの入力ポート。出力0はパススルー先のモニター、出力1はKVMの取り込みチップ
tx_route      = 0x04db   ; 今の入力の組み合わせ(出力0の入力ポート×4+出力1の入力ポート)
board_type    = 0x04dc   ; 基板の種類。tx_routeと合わせて、ポートとピンの対応表の行を選ぶ
hpd_low_wait  = 0x0b01   ; HPDを下げておく時間(ポートごとに16bit)
hpd_low_from  = 0x0b09   ; 同じく開始時刻(ポートごとに32bit)
hpd_low_step  = 0x0b19   ; 同じく段階
rx_clock_wait = 0x0b1d   ; クロック待ちの回数
rx_wait       = 0x0b21   ; 次に進むまでの待ち時間(ポートごとに16bit)
rx_wait_from  = 0x0b29   ; 同じく開始時刻(ポートごとに32bit)
rx_step       = 0x0b39   ; rx_detectの段階
rx_index      = 0x0b3d   ; rx_stageが次に見る番号
rx_retry      = 0x0b3e   ; 信号待ちの失敗回数(ポートごとに16bit)
rx_idle       = 0x0b3e   ; クロックがない状態の回数(16bit)。使っていないポート0のrx_retryを借りる
low_from      = 0x0b40   ; 解像度が低くなった時刻(tickの上から2バイト目、約16秒単位)。同じくポート1
low_done      = 0x0b41   ; 解像度が低いためにつなぎ直したら1

; レジスターバンク0の番地
ar0 = 0x00
ar1 = 0x01
ar2 = 0x02
ar3 = 0x03
ar4 = 0x04
ar5 = 0x05
ar6 = 0x06
ar7 = 0x07

        .area   CODE (ABS,CODE)

        .org    0x0000
reset:
        ljmp    startup

        .org    0x0003
f_0003:
        mov     dptr,#0x08be
        movx    a,@dptr
        anl     a,#0x80
        mov     r7,a
        ret

        .org    0x000b
timer0_vector:
        ljmp    timer0_isr

        .org    0x000e
f_000e:
        mov     dpl,a
        clr     a
        addc    a,#0x04
        mov     dph,a
        clr     a
        movx    @dptr,a
        mov     r5,#0x01

; 受信ポートの信号を検出する。引数r7=ポート、r5=0で続行、1で最初から、2で接続後から。
; 戻り値r7: 0=処理中、1=映像を確定、2=クロックはあるがデータを確定できない、3=クロックがない(PLLがロックしない)。
        .org    0x0019
rx_detect:
        mov     dptr,#0x04f6
        mov     a,r7
        movx    @dptr,a
        clr     a
        inc     dptr
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        inc     dptr
        inc     a
        movx    @dptr,a
        clr     a
        inc     dptr
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        mov     a,r5
        xrl     a,#0x01
        jnz     l_0082
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r3,a
        add     a,#<rx_scdc
        mov     dpl,a
        clr     a
        addc    a,#>rx_scdc
        mov     dph,a
        clr     a
        movx    @dptr,a
        mov     dptr,#tick
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     a,r3
        add     a,acc
        add     a,acc
        add     a,#<rx_wait_from
        mov     dpl,a
        clr     a
        addc    a,#>rx_wait_from
        mov     dph,a
        lcall   c51_lstxdata
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        add     a,#<rx_clock_wait
        mov     dpl,a
        clr     a
        addc    a,#>rx_clock_wait
        mov     dph,a
        clr     a
        movx    @dptr,a
        mov     a,#<rx_step
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#>rx_step
        mov     dph,a
        clr     a
        sjmp    l_00d2
l_0082:
        mov     a,r5
        xrl     a,#0x02
        jnz     l_00e6
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r3,a
        add     a,#<rx_scdc
        mov     dpl,a
        clr     a
        addc    a,#>rx_scdc
        mov     dph,a
        clr     a
        movx    @dptr,a
        mov     dptr,#tick
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     a,r3
        add     a,acc
        add     a,acc
        add     a,#<rx_wait_from
        mov     dpl,a
        clr     a
        addc    a,#>rx_wait_from
        mov     dph,a
        lcall   c51_lstxdata
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        add     a,#<rx_clock_wait
        mov     dpl,a
        clr     a
        addc    a,#>rx_clock_wait
        mov     dph,a
        clr     a
        movx    @dptr,a
        mov     a,#<rx_step
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#>rx_step
        mov     dph,a
        mov     a,#0x01
l_00d2:
        movx    @dptr,a
        mov     a,r7
        add     a,acc
        add     a,#<rx_wait
        mov     dpl,a
        clr     a
        addc    a,#>rx_wait
        mov     dph,a
        clr     a
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        ljmp    l_0748
l_00e6:
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     b,#0x04
        mul     ab
        add     a,#0x29
        mov     r1,a
        mov     a,#0x0b
        addc    a,b
        mov     r2,a
        mov     r3,#0x01
        movx    a,@dptr
        add     a,acc
        add     a,#<rx_wait
        mov     dpl,a
        clr     a
        addc    a,#>rx_wait
        mov     dph,a
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        lcall   elapsed
        mov     a,r7
        jnz     l_0112
        ljmp    l_0748
l_0112:
        mov     dptr,#tick
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r3,a
        add     a,acc
        add     a,acc
        add     a,#<rx_wait_from
        mov     dpl,a
        clr     a
        addc    a,#>rx_wait_from
        mov     dph,a
        lcall   c51_lstxdata
        mov     r7,ar3
        lcall   f_cdff
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        lcall   f_b68b                  ; 異常があれば段階1からやり直す。HPDは下げない
        mov     a,r7
        jz      l_0185
        mov     dptr,#0x04f6
        movx    a,@dptr
        add     a,#<rx_step
        mov     dpl,a
        clr     a
        addc    a,#>rx_step
        mov     dph,a
        movx    a,@dptr
        setb    c
        subb    a,#0x00
        jc      l_0185
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        add     a,#<rx_step
        mov     dpl,a
        clr     a
        addc    a,#>rx_step
        mov     dph,a
        mov     a,#0x01
        movx    @dptr,a
        mov     a,#<rx_clock_wait
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#>rx_clock_wait
        mov     dph,a
        clr     a
        movx    @dptr,a
        mov     a,r7
        add     a,acc
        add     a,#<rx_wait
        mov     dpl,a
        clr     a
        addc    a,#>rx_wait
        mov     dph,a
        clr     a
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
l_0185:
        mov     dptr,#0x04f8
        movx    a,@dptr
        jnz     l_01d8
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        clr     a
        mov     r5,a
        lcall   f_bc7d
        mov     a,r7
        jz      l_01d8
        mov     dptr,#0x04f6
        movx    a,@dptr
        add     a,#<rx_step
        mov     dpl,a
        clr     a
        addc    a,#>rx_step
        mov     dph,a
        movx    a,@dptr
        setb    c
        subb    a,#0x05
        jc      l_01d8
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        add     a,#<rx_step
        mov     dpl,a
        clr     a
        addc    a,#>rx_step
        mov     dph,a
        mov     a,#0x01
        movx    @dptr,a
        mov     a,#<rx_clock_wait
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#>rx_clock_wait
        mov     dph,a
        clr     a
        movx    @dptr,a
        mov     a,r7
        add     a,acc
        add     a,#<rx_wait
        mov     dpl,a
        clr     a
        addc    a,#>rx_wait
        mov     dph,a
        clr     a
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
l_01d8:
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        add     a,#<rx_step
        mov     dpl,a
        clr     a
        addc    a,#>rx_step
        mov     dph,a
        movx    a,@dptr
        cjne    a,#0x08,l_01ea
l_01ea:
        jc      l_01ef
        ljmp    l_0734
l_01ef:
        mov     dptr,#jt_01f6
        mov     r0,a
        add     a,r0
        add     a,r0
        jmp     @a+dptr                 ; rx_stepごとの処理へ
jt_01f6:
        ljmp    l_020e
        ljmp    l_026d
        ljmp    l_0295
        ljmp    l_031b
        ljmp    l_03cd
        ljmp    l_0408
        ljmp    l_061c
        ljmp    l_06fb
l_020e:
        mov     r5,#0x01                ; 段階0: モニターの接続を待ち、そのEDIDからPCに見せるEDIDを用意する
        lcall   f_bd96
        clr     a
        mov     r7,a
        lcall   tx_has_hpd
        mov     a,r7
        xrl     a,#0x01
        jz      l_022a
        mov     r7,#0x01
        lcall   tx_has_hpd
        mov     a,r7
        xrl     a,#0x01
        jz      l_022a
        ljmp    l_0748
l_022a:
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r3,a
        clr     a
        mov     r5,a
        mov     r7,a
        lcall   edid_build
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        lcall   f_5afd
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        lcall   f_a34a
        mov     dptr,#0x04f9
        mov     a,r7
        movx    @dptr,a
        mov     r6,#0x00
        mov     r4,#0x01
        mov     r5,#0x80
        lcall   c51_imul
        mov     a,#0x01
        add     a,r7
        mov     r1,a
        mov     a,#0x00
        addc    a,r6
        mov     r2,a
        mov     r3,#0x01
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x04f9
        movx    a,@dptr
        mov     r5,a
        lcall   edid_limit
        ljmp    l_03a9
l_026d:
        mov     dptr,#0x04f6            ; 段階1: HPDを上げて接続を見せる
        movx    a,@dptr
        mov     r7,a
        mov     r5,#0x01
        lcall   f_ce97
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        mov     r5,#0x01
        lcall   f_cec9
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        lcall   f_c7a8
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        mov     r5,#0x01
        lcall   rx_set_hpd
        sjmp    l_02b4
l_0295:
        mov     dptr,#0x04f6            ; 段階2: クロックを待つ。来なくても200回で次へ
        movx    a,@dptr
        mov     r7,a
        add     a,#<rx_clock_wait
        mov     dpl,a
        clr     a
        addc    a,#>rx_clock_wait
        mov     dph,a
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        lcall   rx_clock_present
        mov     a,r7
        jz      l_02ca
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        lcall   f_c7e5
l_02b4:
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        add     a,#<rx_clock_wait
        mov     dpl,a
        clr     a
        addc    a,#>rx_clock_wait
        mov     dph,a
        clr     a
        movx    @dptr,a
        mov     a,#0x39
        add     a,r7
        ljmp    l_03b0
l_02ca:
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        add     a,#<rx_clock_wait
        mov     dpl,a
        clr     a
        addc    a,#>rx_clock_wait
        mov     dph,a
        movx    a,@dptr
        setb    c
        subb    a,#0xc8
        jnc     l_02e1
        ljmp    l_0748
l_02e1:
        lcall   f_c7e5
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        add     a,acc
        add     a,#<rx_wait
        mov     dpl,a
        clr     a
        addc    a,#>rx_wait
        mov     dph,a
        clr     a
        movx    @dptr,a
        inc     dptr
        mov     a,#0x04
        movx    @dptr,a
        mov     a,#<rx_clock_wait
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#>rx_clock_wait
        mov     dph,a
        clr     a
        movx    @dptr,a
        mov     a,#<rx_step
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#>rx_step
        mov     dph,a
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        clr     a
        mov     dptr,#0x04f7
        movx    @dptr,a
        ljmp    l_0748
l_031b:
        mov     dptr,#0x04f6            ; 段階3: PCが書いたSCDCの設定に合わせて受信回路を初期化する
        movx    a,@dptr
        mov     r7,a
        mov     r5,#0x01
        lcall   f_bbbd
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        mov     r5,#0x01
        lcall   f_9d8d
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        mov     r3,#0x01
        mov     r2,#>rx_scdc
        mov     r1,#<rx_scdc
        lcall   f_de61
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        add     a,#<rx_scdc
        mov     dpl,a
        clr     a
        addc    a,#>rx_scdc
        mov     dph,a
        movx    a,@dptr
        anl     a,#0x01
        mov     r5,a
        lcall   f_d192
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        add     a,#<rx_scdc
        mov     dpl,a
        clr     a
        addc    a,#>rx_scdc
        mov     dph,a
        movx    a,@dptr
        anl     a,#0x02
        mov     r5,a
        lcall   f_c207
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        add     a,#<rx_scdc
        mov     dpl,a
        clr     a
        addc    a,#>rx_scdc
        mov     dph,a
        movx    a,@dptr
        anl     a,#0x02
        mov     r5,a
        lcall   f_cfc0
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        lcall   f_ac23
        lcall   f_c083
        lcall   f_c0d4
        mov     r3,#0xff
        mov     r2,#>s_6c88
        mov     r1,#<s_6c88             ; "RX%bx SCDC%bx"
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     dptr,#0x0524
        movx    @dptr,a
        add     a,#<rx_scdc
        mov     dpl,a
        clr     a
        addc    a,#>rx_scdc
        mov     dph,a
        movx    a,@dptr
        mov     dptr,#0x0525
        movx    @dptr,a
        lcall   printf_verbose
l_03a9:
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        add     a,#<rx_step
l_03b0:
        mov     dpl,a
        clr     a
        addc    a,#>rx_step
        mov     dph,a
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        mov     a,r7
        add     a,acc
        add     a,#<rx_wait
        mov     dpl,a
        clr     a
        addc    a,#>rx_wait
        mov     dph,a
        clr     a
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        ljmp    l_0748
l_03cd:
        mov     dptr,#0x04f8            ; 段階4: 受信PLLを初期化する
        movx    a,@dptr
        jz      l_03fd
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        add     a,#<rx_scdc
        mov     dpl,a
        clr     a
        addc    a,#>rx_scdc
        mov     dph,a
        movx    a,@dptr
        jnb     acc.1,l_03fd
        mov     r5,#0x01
        lcall   f_c0db
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        lcall   f_bd3b
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        lcall   f_c85f
        ljmp    l_065e
l_03fd:
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        lcall   rx_pll_reset
        ljmp    l_065e
l_0408:
        mov     dptr,#0x04f8            ; 段階5: 受信PLLのロックを確かめる
        movx    a,@dptr
        jnz     l_0411
        ljmp    l_058b
l_0411:
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        add     a,#<rx_scdc
        mov     dpl,a
        clr     a
        addc    a,#>rx_scdc
        mov     dph,a
        movx    a,@dptr
        jb      acc.1,l_0426
        ljmp    l_058b
l_0426:
        lcall   f_c488
        mov     a,r7
        jnz     l_042f
        ljmp    l_056b
l_042f:
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        lcall   f_c2e5
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        lcall   f_c4cd
        mov     dptr,#0x04fe
        mov     a,r7
        movx    @dptr,a
        mov     r3,#0xff
        mov     r2,#>s_6c98
        mov     r1,#<s_6c98             ; " ANACDR bandout = %.2bx"
        mov     dptr,#0x0721
        movx    @dptr,a
        lcall   printf
        mov     r7,#0x64
        mov     r6,#0x00
        lcall   delay_us
        lcall   f_c0d4
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        mov     r5,#0x01
        lcall   f_c08a
        mov     dptr,#0x04fa
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x04fe
        movx    a,@dptr
        add     a,r7
        mov     dptr,#0x04fc
        movx    @dptr,a
l_0473:
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x04fa
        movx    a,@dptr
        mov     r6,a
        mov     dptr,#0x04fe
        movx    a,@dptr
        add     a,r6
        mov     r5,a
        lcall   f_c251
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        mov     r5,#0x01
        lcall   f_c0db
        mov     r7,#0x64
        mov     r6,#0x00
        lcall   delay_us
        lcall   f_c0d4
        mov     r7,#0x01
        mov     r6,#0x00
        lcall   delay_ms
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        lcall   f_c488
        mov     a,r7
        jnz     l_04d7
        mov     dptr,#0x04fb
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        mov     dptr,#0x04fa
        movx    a,@dptr
        dec     a
        movx    @dptr,a
        mov     r3,#0xff
        mov     r2,#>s_6cb2
        mov     r1,#<s_6cb2             ; " uci=  %bx uccount=  %bx"
        movx    a,@dptr
        mov     dptr,#0x0721
        movx    @dptr,a
        mov     dptr,#0x04fb
        movx    a,@dptr
        mov     dptr,#0x0722
        movx    @dptr,a
        lcall   printf
        mov     dptr,#0x04fb
        movx    a,@dptr
        setb    c
        subb    a,#0x0a
        jnc     l_04df
l_04d7:
        mov     dptr,#0x04fa
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        sjmp    l_0473
l_04df:
        mov     dptr,#0x04fa
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x04fe
        movx    a,@dptr
        add     a,r7
        mov     dptr,#0x04fd
        movx    @dptr,a
        add     a,#0xfb
        mov     r7,a
        mov     dptr,#0x04fc
        movx    a,@dptr
        mov     r6,a
        mov     a,r7
        clr     c
        subb    a,r6
        jnc     l_0500
        lcall   f_c083
        ljmp    l_0748
l_0500:
        mov     dptr,#0x04fc
        movx    a,@dptr
        mov     r7,a
        inc     dptr
        movx    a,@dptr
        clr     c
        subb    a,r7
        mov     r7,a
        clr     a
        subb    a,#0x00
        clr     c
        rrc     a
        mov     a,r7
        rrc     a
        mov     r7,a
        inc     dptr
        movx    a,@dptr
        add     a,r7
        mov     r5,a
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        lcall   f_c251
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        mov     r5,#0x01
        lcall   f_c0db
        mov     r7,#0x64
        mov     r6,#0x00
        lcall   delay_us
        lcall   f_c0d4
        mov     r3,#0xff
        mov     r2,#>s_6ccd
        mov     r1,#<s_6ccd             ; " ucBandoutValuemax=%bx ucBandoutValuemin=%bx software set bandout = %bx"
        mov     dptr,#0x04fd
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0721
        movx    @dptr,a
        mov     dptr,#0x04fc
        movx    a,@dptr
        mov     dptr,#0x0722
        movx    @dptr,a
        mov     r5,a
        clr     c
        mov     a,r7
        subb    a,r5
        mov     r7,a
        clr     a
        subb    a,#0x00
        clr     c
        rrc     a
        mov     a,r7
        rrc     a
        mov     r7,a
        mov     dptr,#0x04fe
        movx    a,@dptr
        add     a,r7
        mov     dptr,#0x0723
        movx    @dptr,a
        lcall   printf
        mov     dptr,#0x04f6
        movx    a,@dptr
        add     a,#0x39
        ljmp    l_06c1
l_056b:
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        lcall   f_c85f
        mov     dptr,#0x04f6
        movx    a,@dptr
        add     a,acc
        add     a,#<rx_wait
        mov     dpl,a
        clr     a
        addc    a,#>rx_wait
        mov     dph,a
        clr     a
        movx    @dptr,a
        inc     dptr
        mov     a,#0x04
        movx    @dptr,a
        ljmp    l_0748
l_058b:
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        lcall   rx_pll_locked
        mov     a,r7
        mov     dptr,#0x04f6
        jz      l_05df
        movx    a,@dptr
        mov     r7,a
        mov     r5,#0x01
        lcall   f_bc1d
        lcall   f_b89a
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        lcall   f_aa06
        lcall   f_7dde
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        lcall   f_8fa3
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        add     a,#<rx_step
        mov     dpl,a
        clr     a
        addc    a,#>rx_step
        mov     dph,a
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        mov     a,r7
        add     a,acc
        add     a,#<rx_wait
        mov     dpl,a
        clr     a
        addc    a,#>rx_wait
        mov     dph,a
        clr     a
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        mov     r3,#0xff
        mov     r2,#>s_6d17
        mov     r1,#<s_6d17             ; "RX%bx lock"
        sjmp    l_0611
l_05df:
        movx    a,@dptr                 ; ロックしなければPLLを初期化し、段階3からやり直す(理由3)
        mov     r7,a
        lcall   rx_pll_reset
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        add     a,acc
        add     a,#<rx_wait
        mov     dpl,a
        clr     a
        addc    a,#>rx_wait
        mov     dph,a
        clr     a
        movx    @dptr,a
        inc     dptr
        mov     a,#0x04
        movx    @dptr,a
        mov     a,#<rx_step
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#>rx_step
        mov     dph,a
        mov     a,#0x03
        movx    @dptr,a
        mov     dptr,#0x04f7
        movx    @dptr,a
        mov     r3,#0xff
        mov     r2,#>s_6d24
        mov     r1,#<s_6d24             ; "RX%bx unlock"
l_0611:
        mov     dptr,#0x0524
        mov     a,r7
        movx    @dptr,a
        lcall   printf_verbose
        ljmp    l_0748
l_061c:
        mov     dptr,#0x04f8            ; 段階6: データを確定する
        movx    a,@dptr
        jz      l_0695
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        add     a,#<rx_scdc
        mov     dpl,a
        clr     a
        addc    a,#>rx_scdc
        mov     dph,a
        movx    a,@dptr
        jnb     acc.1,l_0695
        lcall   rx_lock_ana
        mov     a,r7
        xrl     a,#0x01
        jnz     l_0679
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        mov     r5,#0x01
        lcall   f_bc1d
        lcall   f_b89a
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        lcall   f_aa06
        lcall   f_7dde
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        clr     a
        mov     r5,a
        lcall   f_d01f
l_065e:
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        add     a,acc
        add     a,#<rx_wait
        mov     dpl,a
        clr     a
        addc    a,#>rx_wait
        mov     dph,a
        clr     a
        movx    @dptr,a
        inc     dptr
        mov     a,#0x04
        movx    @dptr,a
        mov     a,#0x39
        add     a,r7
        sjmp    l_06c1
l_0679:
        mov     r3,#0xff
        mov     r2,#>s_6d33
        mov     r1,#<s_6d33             ; "ANACDR EQ Fail"
        lcall   printf
        mov     dptr,#0x04f6
        movx    a,@dptr
        add     a,#<rx_step
        mov     dpl,a
        clr     a
        addc    a,#>rx_step
        mov     dph,a
        mov     a,#0x06
        movx    @dptr,a
        ljmp    l_0748
l_0695:
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        lcall   rx_lock
        mov     dptr,#0x04f6
        movx    a,@dptr
        cjne    r7,#0x01,l_06cd
        mov     r7,a
        clr     a
        mov     r5,a
        lcall   f_cec9
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        add     a,acc
        add     a,#<rx_wait
        mov     dpl,a
        clr     a
        addc    a,#>rx_wait
        mov     dph,a
        clr     a
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        mov     a,#<rx_step
        add     a,r7
l_06c1:
        mov     dpl,a
        clr     a
        addc    a,#>rx_step
        mov     dph,a
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        sjmp    l_0748
l_06cd:
        mov     r7,a                    ; 確定できなければ段階6のまま(理由2)
        add     a,#<rx_step
        mov     dpl,a
        clr     a
        addc    a,#>rx_step
        mov     dph,a
        mov     a,#0x06
        movx    @dptr,a
        mov     dptr,#0x04f7
        mov     a,#0x02
        movx    @dptr,a
        mov     a,r7
        add     a,acc
        add     a,#<rx_wait
        mov     dpl,a
        clr     a
        addc    a,#>rx_wait
        mov     dph,a
        clr     a
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        mov     r3,#0xff
        mov     r2,#>s_6d45
        mov     r1,#<s_6d45             ; "EQ Fail"
        lcall   printf
        sjmp    l_0748
l_06fb:
        lcall   f_7dde                  ; 段階7: 完了(理由1)
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        mov     r5,#0x01
        lcall   f_bd96
        clr     a
        mov     r7,a
        lcall   f_cb1d
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        add     a,#<rx_step
        mov     dpl,a
        clr     a
        addc    a,#>rx_step
        mov     dph,a
        clr     a
        movx    @dptr,a
        mov     a,r7
        add     a,acc
        add     a,#<rx_wait
        mov     dpl,a
        clr     a
        addc    a,#>rx_wait
        mov     dph,a
        clr     a
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        mov     dptr,#0x04f7
        inc     a
        movx    @dptr,a
        sjmp    l_0748
l_0734:
        clr     a
        mov     dptr,#0x04f7
        movx    @dptr,a
        mov     dptr,#0x04f6
        movx    a,@dptr
        add     a,#<rx_step
        mov     dpl,a
        clr     a
        addc    a,#>rx_step
        mov     dph,a
        clr     a
        movx    @dptr,a
l_0748:
        mov     dptr,#0x04f7
        movx    a,@dptr
        mov     r7,a
        ret

        .org    0x074e
f_074e:
        mov     dptr,#0x0504
        mov     a,r3
        movx    @dptr,a
        inc     dptr
        mov     a,r2
        movx    @dptr,a
        inc     dptr
        mov     a,r1
        movx    @dptr,a
        inc     dptr
        mov     a,r5
        movx    @dptr,a
        mov     dptr,#0x050a
        mov     a,#0x01
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        mov     a,r5
        xrl     a,#0x04
        jz      l_0774
        mov     dptr,#0x0507
        movx    a,@dptr
        xrl     a,#0x05
        jz      l_0774
        ljmp    l_08ab
l_0774:
        mov     dptr,#0x0504
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        lcall   c51_cldptr
        jb      acc.0,l_079c
        mov     r3,#0xff
        mov     r2,#>t_e082
        mov     r1,#<t_e082
        clr     a
        mov     dptr,#0x0511
        movx    @dptr,a
        mov     r5,a
        lcall   f_b4dc
        mov     r3,#0xff
        mov     r2,#>t_e082
        mov     r1,#<t_e082
        sjmp    l_07c2
l_079c:
        mov     dptr,#0x0504
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        lcall   c51_cldptr
        jb      acc.1,l_07dd
        mov     r3,#0x01
        mov     r2,#0x00
        mov     r1,#0x01
        clr     a
        mov     dptr,#0x0511
        movx    @dptr,a
        mov     r5,a
        lcall   f_b4dc
        mov     r3,#0x01
        mov     r2,#0x00
        mov     r1,#0x01
l_07c2:
        clr     a
        mov     dptr,#0x0511
        movx    @dptr,a
        mov     r5,#0x01
        lcall   f_b4dc
        mov     r3,#0xff
        mov     r2,#>t_e102
        mov     r1,#<t_e102
        lcall   f_b4d4
        mov     r3,#0xff
        mov     r2,#>t_e102
        mov     r1,#<t_e102
        sjmp    l_0816
l_07dd:
        mov     dptr,#0x0504
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        lcall   c51_cldptr
        jb      acc.2,l_0833
        mov     r3,#0x01
        mov     r2,#0x00
        mov     r1,#0x01
        clr     a
        mov     dptr,#0x0511
        movx    @dptr,a
        mov     r5,a
        lcall   f_b4dc
        mov     r3,#0x01
        mov     r2,#0x00
        mov     r1,#0x01
        clr     a
        mov     dptr,#0x0511
        movx    @dptr,a
        mov     r5,#0x01
        lcall   f_b4dc
        lcall   f_b4ce
        mov     r3,#0x01
        mov     r2,#0x00
        mov     r1,#0x81
l_0816:
        mov     dptr,#0x0511
        mov     a,#0x01
        movx    @dptr,a
        mov     r5,a
        lcall   f_b4dc
        mov     r3,#0xff
        mov     r2,#>t_e182
        mov     r1,#<t_e182
        mov     a,#0x02
        lcall   f_b4d6
        mov     r3,#0xff
        mov     r2,#>t_e182
        mov     r1,#<t_e182
        sjmp    l_088f
l_0833:
        mov     dptr,#0x0504
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        lcall   c51_cldptr
        anl     a,#0x07
        xrl     a,#0x07
        jnz     l_089a
        mov     r3,#0x01
        mov     r2,#0x00
        mov     r1,#0x01
        mov     dptr,#0x0511
        movx    @dptr,a
        mov     r5,a
        lcall   f_b4dc
        mov     r3,#0x01
        mov     r2,#0x00
        mov     r1,#0x01
        clr     a
        mov     dptr,#0x0511
        movx    @dptr,a
        mov     r5,#0x01
        lcall   f_b4dc
        lcall   f_b4ce
        mov     r3,#0x01
        mov     r2,#0x00
        mov     r1,#0x81
        mov     dptr,#0x0511
        mov     a,#0x01
        movx    @dptr,a
        mov     r5,a
        lcall   f_b4dc
        mov     r3,#0x01
        mov     r2,#0x01
        mov     r1,#0x01
        mov     dptr,#0x0511
        mov     a,#0x02
        movx    @dptr,a
        clr     a
        mov     r5,a
        lcall   f_b4dc
        mov     r3,#0x01
        mov     r2,#0x01
        mov     r1,#0x01
l_088f:
        mov     dptr,#0x0511
        mov     a,#0x02
        movx    @dptr,a
        mov     r5,#0x01
        lcall   f_b4dc
l_089a:
        lcall   f_c32c
        mov     r3,#0x01
        mov     r2,#0x01
        mov     r1,#0x81
        mov     r7,#0x01
        lcall   f_c334
        mov     r7,#0x01
        ret
l_08ab:
        mov     dptr,#0x0504
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        lcall   c51_cldptr
        jb      acc.0,l_08cb
        mov     r3,#0xff
        mov     r2,#>t_e082
        mov     r1,#<t_e082
        clr     a
        mov     dptr,#0x0511
        movx    @dptr,a
        mov     r5,a
        lcall   f_b4dc
l_08cb:
        mov     dptr,#0x0504
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        lcall   c51_cldptr
        jb      acc.1,l_08e5
        mov     r3,#0xff
        mov     r2,#>t_e102
        mov     r1,#<t_e102
        lcall   f_b4d4
l_08e5:
        mov     dptr,#0x0504
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        lcall   c51_cldptr
        jb      acc.2,l_0907
        mov     r3,#0xff
        mov     r2,#>t_e182
        mov     r1,#<t_e182
        mov     dptr,#0x0511
        mov     a,#0x02
        movx    @dptr,a
        clr     a
        mov     r5,a
        lcall   f_b4dc
l_0907:
        mov     dptr,#0x0504
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x0001
        lcall   c51_cldoptr
        jb      acc.0,l_092b
        mov     r3,#0xff
        mov     r2,#>t_e082
        mov     r1,#<t_e082
        clr     a
        mov     dptr,#0x0511
        movx    @dptr,a
        mov     r5,#0x01
        lcall   f_b4dc
l_092b:
        mov     dptr,#0x0504
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x0001
        lcall   c51_cldoptr
        jb      acc.1,l_094f
        mov     r3,#0xff
        mov     r2,#>t_e102
        mov     r1,#<t_e102
        mov     dptr,#0x0511
        mov     a,#0x01
        movx    @dptr,a
        mov     r5,a
        lcall   f_b4dc
l_094f:
        mov     dptr,#0x0504
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x0001
        lcall   c51_cldoptr
        jb      acc.2,l_0974
        mov     r3,#0xff
        mov     r2,#>t_e182
        mov     r1,#<t_e182
        mov     dptr,#0x0511
        mov     a,#0x02
        movx    @dptr,a
        mov     r5,#0x01
        lcall   f_b4dc
l_0974:
        lcall   f_c32c
        mov     r3,#0x01
        mov     r2,#0x01
        mov     r1,#0x81
        mov     r7,#0x01
        lcall   f_c334
        mov     dptr,#0x0507
        movx    a,@dptr
        jz      l_098b
        ljmp    l_0a62
l_098b:
        mov     dptr,#0x0504
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        lcall   c51_cldptr
        jb      acc.0,l_09af
        mov     dptr,#0x0001
        lcall   c51_cldoptr
        jb      acc.0,l_09af
        mov     r3,#0xff
        mov     r2,#>t_e082
        mov     r1,#<t_e082
        clr     a
        ljmp    l_0a76
l_09af:
        mov     dptr,#0x0504
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        lcall   c51_cldptr              ; パススルー先のEDIDを読めていれば、KVMのEDIDは使わない
        jb      acc.0,l_09fe            ; この2行を消すと、エミュレーターでは常にKVMのEDIDを見せる(実機では未確認)
        mov     dptr,#0x0001
        lcall   c51_cldoptr
        jnb     acc.0,l_09fe
        mov     r3,#0x01
        mov     r2,#0x01
        mov     r1,#0x81
        clr     a
        mov     dptr,#0x0511
        movx    @dptr,a
        mov     r5,a
        lcall   f_b4dc
        mov     r2,#0x02
        mov     r1,#0x01
        lcall   f_b4d2
        mov     r3,#0x01
        mov     r2,#0x02
        mov     r1,#0x81
        mov     dptr,#0x0511
        mov     a,#0x02
        movx    @dptr,a
        clr     a
        mov     r5,a
        lcall   f_b4dc
        lcall   f_c32c
        mov     dptr,#0x04c1
        movx    a,@dptr
        mov     dptr,#0x04c0
        movx    @dptr,a
        ljmp    l_0ac9
l_09fe:
        mov     dptr,#0x0504
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        lcall   c51_cldptr
        jb      acc.0,l_0a12
        ljmp    l_0ac9
l_0a12:
        mov     dptr,#0x0001
        lcall   c51_cldoptr
        jnb     acc.0,l_0a1e
        ljmp    l_0ac9
l_0a1e:
        mov     r3,#0x01
        mov     r2,#0x00
        mov     r1,#0x01
        clr     a
        mov     dptr,#0x0511
        movx    @dptr,a
        mov     r5,#0x01
        lcall   f_b4dc
        mov     r3,#0x01
        mov     r2,#0x00
        mov     r1,#0x81
        mov     dptr,#0x0511
        mov     a,#0x01
        movx    @dptr,a
        mov     r5,a
        lcall   f_b4dc
        mov     r3,#0x01
        mov     r2,#0x01
        mov     r1,#0x01
        mov     dptr,#0x0511
        mov     a,#0x02
        movx    @dptr,a
        mov     r5,#0x01
        lcall   f_b4dc
        mov     r3,#0x01
        mov     r2,#0x01
        mov     r1,#0x81
        mov     r7,#0x01
        lcall   f_c334
        mov     dptr,#0x04c0
        movx    a,@dptr
        inc     dptr
        movx    @dptr,a
        sjmp    l_0ac9
l_0a62:
        mov     dptr,#0x0507
        movx    a,@dptr
        mov     r7,a
        xrl     a,#0x01
        jz      l_0ac9
        mov     a,r7
        xrl     a,#0x02
        jnz     l_0ac9
        mov     r3,#0xff
        mov     r2,#>t_e082
        mov     r1,#<t_e082
l_0a76:
        mov     dptr,#0x0511
        movx    @dptr,a
        mov     r5,a
        lcall   f_b4dc
        mov     r3,#0xff
        mov     r2,#>t_e102
        mov     r1,#<t_e102
        lcall   f_b4d4
        mov     r3,#0xff
        mov     r2,#>t_e182
        mov     r1,#<t_e182
        mov     dptr,#0x0511
        mov     a,#0x02
        movx    @dptr,a
        clr     a
        mov     r5,a
        lcall   f_b4dc
        mov     r3,#0xff
        mov     r2,#>t_e082
        mov     r1,#<t_e082
        clr     a
        mov     dptr,#0x0511
        movx    @dptr,a
        mov     r5,#0x01
        lcall   f_b4dc
        mov     r3,#0xff
        mov     r2,#>t_e102
        mov     r1,#<t_e102
        mov     dptr,#0x0511
        mov     a,#0x01
        movx    @dptr,a
        mov     r5,a
        lcall   f_b4dc
        mov     r3,#0xff
        mov     r2,#>t_e182
        mov     r1,#<t_e182
        mov     dptr,#0x0511
        mov     a,#0x02
        movx    @dptr,a
        mov     r5,#0x01
        lcall   f_b4dc
l_0ac9:
        mov     dptr,#0x0508
        mov     a,#0x01
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        mov     dptr,#0x0508
        movx    a,@dptr
        mov     r5,a
        clr     a
        mov     r7,a
        lcall   f_d29b
        mov     dptr,#0x0509
        movx    a,@dptr
        mov     r5,a
        mov     r7,#0x01
        lcall   f_d29b
        mov     r3,#0xff
        mov     r2,#>s_c9c9
        mov     r1,#<s_c9c9             ; "HD-DV:%bx,%bx"
        mov     dptr,#0x0508
        movx    a,@dptr
        mov     dptr,#0x0524
        movx    @dptr,a
        mov     dptr,#0x0509
        movx    a,@dptr
        mov     dptr,#0x0525
        movx    @dptr,a
        lcall   printf_verbose
        clr     a
        mov     dptr,#0x050c
        movx    @dptr,a
        lcall   f_0003
        mov     a,r7
        jz      l_0b2e
        clr     a
        mov     r7,a
        lcall   f_9cdf
        mov     dptr,#0x0508
        mov     a,r7
        movx    @dptr,a
        mov     r7,#0x01
        lcall   f_9cdf
        mov     dptr,#0x0509
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0x0508
        movx    a,@dptr
        jnz     l_0b2e
        inc     dptr
        movx    a,@dptr
        cjne    a,#0x01,l_0b2e
        mov     dptr,#0x050c
        mov     a,#0x01
        movx    @dptr,a
l_0b2e:
        mov     dptr,#0x04e1
        movx    a,@dptr
        jz      l_0b5c
        mov     r5,#0x01
        clr     a
        mov     r7,a
        lcall   f_915a
        mov     dptr,#0x0508
        mov     a,r7
        movx    @dptr,a
        mov     r5,#0x01
        mov     r7,#0x01
        lcall   f_915a
        mov     dptr,#0x0509
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0x0508
        movx    a,@dptr
        cjne    a,#0x01,l_0b5c
        inc     dptr
        movx    a,@dptr
        jnz     l_0b5c
        mov     dptr,#0x050c
        inc     a
        movx    @dptr,a
l_0b5c:
        mov     dptr,#0x050c
        movx    a,@dptr
        xrl     a,#0x01
        jnz     l_0b9b
        mov     r3,#0x01
        mov     r2,#0x01
        mov     r1,#0x81
        mov     dptr,#0x0511
        movx    @dptr,a
        mov     r5,a
        lcall   f_b4dc
        mov     r3,#0x01
        mov     r2,#0x02
        mov     r1,#0x01
        lcall   f_b4d4
        mov     r3,#0x01
        mov     r2,#0x00
        mov     r1,#0x01
        clr     a
        mov     dptr,#0x0511
        movx    @dptr,a
        mov     r5,#0x01
        lcall   f_b4dc
        mov     r3,#0x01
        mov     r2,#0x00
        mov     r1,#0x81
        mov     dptr,#0x0511
        mov     a,#0x01
        movx    @dptr,a
        mov     r5,a
        lcall   f_b4dc
l_0b9b:
        mov     dptr,#0x050b
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x050a
        movx    a,@dptr
        anl     a,r7
        mov     r7,a
        ret
l_0ba7:
        mov     a,@r1
        inc     r1
        mov     @r0,a
        inc     r0
        djnz    r7,l_0ba7
        sjmp    l_0bf5
l_0baf:
        mov     a,@r1
        inc     r1
        movx    @r0,a
        inc     r0
        djnz    r7,l_0baf
        sjmp    l_0bf5
l_0bb7:
        mov     dpl,r0
        mov     dph,r4
l_0bbb:
        mov     a,@r1
        inc     r1
        movx    @dptr,a
        inc     dptr
        djnz    r7,l_0bbb
        sjmp    l_0bf5
l_0bc3:
        movx    a,@r1
        inc     r1
        mov     @r0,a
        inc     r0
        djnz    r7,l_0bc3
        sjmp    l_0c43
l_0bcb:
        movx    a,@r1
        inc     r1
        movx    @r0,a
        inc     r0
        djnz    r7,l_0bcb
        sjmp    l_0c43
l_0bd3:
        mov     dpl,r0
        mov     dph,r4
l_0bd7:
        movx    a,@r1
        inc     r1
        movx    @dptr,a
        inc     dptr
        djnz    r7,l_0bd7
        sjmp    l_0c43
l_0bdf:
        mov     dpl,r1
        mov     dph,r2
l_0be3:
        movx    a,@dptr
        inc     dptr
        mov     @r0,a
        inc     r0
        djnz    r7,l_0be3
        sjmp    l_0c43
l_0beb:
        mov     dpl,r1
        mov     dph,r2
l_0bef:
        movx    a,@dptr
        inc     dptr
        movx    @r0,a
        inc     r0
        djnz    r7,l_0bef
l_0bf5:
        sjmp    l_0c43
jt_0bf7:
        sjmp    l_0bcb
        sjmp    l_0bf5
        sjmp    l_0bc3
        sjmp    l_0bd3
        sjmp    l_0c6a
        sjmp    l_0bf5
        sjmp    l_0c38
        sjmp    l_0c17
        sjmp    l_0baf
        sjmp    l_0bf5
        sjmp    l_0ba7
        sjmp    l_0bb7
        sjmp    l_0beb
        sjmp    l_0bf5
        sjmp    l_0bdf
        sjmp    l_0c4a
l_0c17:
        mov     dpl,r1
        mov     dph,r2
        mov     a,r4
        mov     r2,a
l_0c1d:
        clr     a
        movc    a,@a+dptr
        inc     dptr
        xch     a,r0
        xch     a,dpl
        xch     a,r0
        xch     a,r4
        xch     a,dph
        xch     a,r4
        movx    @dptr,a
        inc     dptr
        xch     a,r0
        xch     a,dpl
        xch     a,r0
        xch     a,r4
        xch     a,dph
        xch     a,r4
        djnz    r7,l_0c1d
        djnz    r6,l_0c1d
        sjmp    l_0c45
l_0c38:
        mov     dpl,r1
        mov     dph,r2
l_0c3c:
        clr     a
        movc    a,@a+dptr
        inc     dptr
        mov     @r0,a
        inc     r0
        djnz    r7,l_0c3c
l_0c43:
        mov     a,r4
        mov     r2,a
l_0c45:
        mov     r1,b
        mov     a,r5
        mov     r3,a
        ret
l_0c4a:
        mov     dpl,r1
        mov     dph,r2
        mov     a,r4
        mov     r2,a
l_0c50:
        movx    a,@dptr
        inc     dptr
        xch     a,r0
        xch     a,dpl
        xch     a,r0
        xch     a,r4
        xch     a,dph
        xch     a,r4
        movx    @dptr,a
        inc     dptr
        xch     a,r0
        xch     a,dpl
        xch     a,r0
        xch     a,r4
        xch     a,dph
        xch     a,r4
        djnz    r7,l_0c50
        djnz    r6,l_0c50
        sjmp    l_0c45
l_0c6a:
        mov     dpl,r1
        mov     dph,r2
l_0c6e:
        clr     a
        movc    a,@a+dptr
        inc     dptr
        movx    @r0,a
        inc     r0
        djnz    r7,l_0c6e
        sjmp    l_0c43

; 以下、C51のランタイム
        .org    0x0c77
c51_copy:
        mov     b,r0
        mov     a,r7
        jz      l_0c7d
        inc     r6
l_0c7d:
        orl     a,r6
        jz      l_0c43
        mov     b,r0
        mov     a,r5
        add     a,#0x02
        cjne    a,#0x04,l_0c88
l_0c88:
        jnc     l_0c43
        mov     dpl,a
        mov     a,r3
        add     a,#0x02
        cjne    a,#0x04,l_0c92
l_0c92:
        jnc     l_0c43
        rl      a
        rl      a
        orl     a,dpl
        rl      a
        mov     dptr,#jt_0bf7
        jmp     @a+dptr

        .org    0x0c9d
c51_cldptr:
        cjne    r3,#0x01,l_0ca6
        mov     dpl,r1
        mov     dph,r2
        movx    a,@dptr
        ret
l_0ca6:
        jnc     l_0caa
        mov     a,@r1
        ret
l_0caa:
        cjne    r3,#0xfe,l_0caf
        movx    a,@r1
        ret
l_0caf:
        mov     dpl,r1
        mov     dph,r2
        clr     a
        movc    a,@a+dptr
        ret

        .org    0x0cb6
c51_cldoptr:
        cjne    r3,#0x01,l_0cc5
        mov     a,dpl
        add     a,r1
        mov     dpl,a
        mov     a,dph
        addc    a,r2
        mov     dph,a
        movx    a,@dptr
        ret
l_0cc5:
        jnc     l_0ccd
        mov     a,r1
        add     a,dpl
        mov     r0,a
        mov     a,@r0
        ret
l_0ccd:
        cjne    r3,#0xfe,l_0cd6
        mov     a,r1
        add     a,dpl
        mov     r0,a
        movx    a,@r0
        ret
l_0cd6:
        mov     a,dpl
        add     a,r1
        mov     dpl,a
        mov     a,dph
        addc    a,r2
        mov     dph,a
        clr     a
        movc    a,@a+dptr
        ret

        .org    0x0ce3
f_0ce3:
        cjne    r3,#0x01,l_0cec
        mov     dpl,r1
        mov     dph,r2
        movx    @dptr,a
        ret
l_0cec:
        jnc     l_0cf0
        mov     @r1,a
        ret
l_0cf0:
        cjne    r3,#0xfe,l_0cf4
        movx    @r1,a
l_0cf4:
        ret

        .org    0x0cf5
c51_cstoptr:
        mov     r0,a
        cjne    r3,#0x01,l_0d06
        mov     a,dpl
        add     a,r1
        mov     dpl,a
        mov     a,dph
        addc    a,r2
        mov     dph,a
        mov     a,r0
        movx    @dptr,a
        ret
l_0d06:
        jnc     l_0d0e
        mov     a,r1
        add     a,dpl
        xch     a,r0
        mov     @r0,a
        ret
l_0d0e:
        cjne    r3,#0xfe,l_0d16
        mov     a,r1
        add     a,dpl
        xch     a,r0
        movx    @r0,a
l_0d16:
        ret

        .org    0x0d17
c51_imul:
        mov     a,r7
        mov     b,r5
        mul     ab
        mov     r0,b
        xch     a,r7
        mov     b,r4
        mul     ab
        add     a,r0
        xch     a,r6
        mov     b,r5
        mul     ab
        add     a,r6
        mov     r6,a
        ret

        .org    0x0d29
c51_uidiv:
        cjne    r4,#0x00,l_0d37
        cjne    r6,#0x00,l_0d58
        mov     a,r7
        mov     b,r5
        div     ab
        mov     r7,a
        mov     r5,b
        ret
l_0d37:
        clr     a
        xch     a,r4
        mov     r0,a
        mov     b,#0x08
l_0d3d:
        mov     a,r7
        add     a,r7
        mov     r7,a
        mov     a,r6
        rlc     a
        mov     r6,a
        mov     a,r4
        rlc     a
        mov     r4,a
        mov     a,r6
        subb    a,r5
        mov     a,r4
        subb    a,r0
        jc      l_0d51
        mov     r4,a
        mov     a,r6
        subb    a,r5
        mov     r6,a
        inc     r7
l_0d51:
        djnz    b,l_0d3d
        clr     a
        xch     a,r6
        mov     r5,a
        ret
l_0d58:
        mov     a,r5
        mov     r0,a
        mov     b,a
        mov     a,r6
        div     ab
        jb      psw.2,l_0d7d
        mov     r6,a
        mov     r5,b
        mov     b,#0x08
l_0d67:
        mov     a,r7
        add     a,r7
        mov     r7,a
        mov     a,r5
        rlc     a
        mov     r5,a
        jc      l_0d76
        subb    a,r0
        jnc     l_0d78
        djnz    b,l_0d67
        ret
l_0d76:
        clr     c
        subb    a,r0
l_0d78:
        mov     r5,a
        inc     r7
        djnz    b,l_0d67
l_0d7d:
        ret

; @dptrの16bit値にb:aを足す。
        .org    0x0d7e
c51_iildx:
        xch     a,b
        mov     r0,a
        inc     dptr
        movx    a,@dptr
        add     a,r0
        movx    @dptr,a
        xch     a,b
        mov     r0,a
        mov     a,dpl
        dec     dpl
        jnz     l_0d90
        dec     dph
l_0d90:
        movx    a,@dptr
        addc    a,r0
        movx    @dptr,a
        ret

        .org    0x0d94
f_0d94:
        cjne    r3,#0x01,l_0da1
        mov     dpl,r1
        mov     dph,r2
        movx    @dptr,a
        mov     a,b
        inc     dptr
        movx    @dptr,a
        ret
l_0da1:
        jnc     l_0da9
        mov     @r1,a
        inc     r1
        mov     @r1,b
        dec     r1
        ret
l_0da9:
        cjne    r3,#0xfe,l_0db2
        movx    @r1,a
        mov     a,b
        inc     r1
        movx    @r1,a
        dec     r1
l_0db2:
        ret

        .org    0x0db3
f_0db3:
        mov     a,r0
        mov     b,r7
        mul     ab
        xch     a,r4
        mov     b,r3
        mul     ab
        add     a,r4
        mov     r4,a
        mov     a,r1
        mov     b,r6
        mul     ab
        add     a,r4
        mov     r4,a
        mov     b,r2
        mov     a,r5
        mul     ab
        add     a,r4
        mov     r4,a
        mov     a,r2
        mov     b,r6
        mul     ab
        xch     a,r5
        mov     r0,b
        mov     b,r3
        mul     ab
        add     a,r5
        xch     a,r4
        addc    a,r0
        add     a,b
        mov     r5,a
        mov     a,r1
        mov     b,r7
        mul     ab
        add     a,r4
        xch     a,r5
        addc    a,b
        mov     r4,a
        mov     a,r3
        mov     b,r6
        mul     ab
        mov     r6,a
        mov     r1,b
        mov     a,r3
        mov     b,r7
        mul     ab
        xch     a,r7
        xch     a,b
        add     a,r6
        xch     a,r5
        addc    a,r1
        mov     r6,a
        clr     a
        addc    a,r4
        mov     r4,a
        mov     a,r2
        mul     ab
        add     a,r5
        xch     a,r6
        addc    a,b
        mov     r5,a
        clr     a
        addc    a,r4
        mov     r4,a
        ret

        .org    0x0e02
f_0e02:
        mov     a,r3
        subb    a,r7
        mov     b,a
        mov     a,r2
        subb    a,r6
        orl     b,a
        mov     a,r1
        subb    a,r5
        orl     b,a
        mov     a,r4
        xrl     a,#0x80
        xch     a,r0
        xrl     a,#0x80
        subb    a,r0
        orl     a,b
        ret

        .org    0x0e18
f_0e18:
        mov     a,r3
        subb    a,r7
        mov     b,a
        mov     a,r2
        subb    a,r6
        orl     b,a
        mov     a,r1
        subb    a,r5
        orl     b,a
        mov     a,r0
        subb    a,r4
        orl     a,b
        ret

        .org    0x0e29
f_0e29:
        mov     a,r0
        jz      l_0e3b
l_0e2c:
        mov     a,r4
        clr     c
        rrc     a
        mov     r4,a
        mov     a,r5
        rrc     a
        mov     r5,a
        mov     a,r6
        rrc     a
        mov     r6,a
        mov     a,r7
        rrc     a
        mov     r7,a
        djnz    r0,l_0e2c
l_0e3b:
        ret

        .org    0x0e3c
f_0e3c:
        mov     a,r0
        jz      l_0e4e
l_0e3f:
        mov     a,r7
        clr     c
        rlc     a
        mov     r7,a
        mov     a,r6
        rlc     a
        mov     r6,a
        mov     a,r5
        rlc     a
        mov     r5,a
        mov     a,r4
        rlc     a
        mov     r4,a
        djnz    r0,l_0e3f
l_0e4e:
        ret

        .org    0x0e4f
f_0e4f:
        cjne    r3,#0x01,l_0e59
        mov     dpl,r1
        mov     dph,r2
        ljmp    c51_lldxdata
l_0e59:
        jnc     l_0e60
        mov     a,r1
        mov     r0,a
        ljmp    l_0f5e
l_0e60:
        cjne    r3,#0xfe,l_0e68
        mov     a,r1
        mov     r0,a
        ljmp    l_0f76
l_0e68:
        mov     dpl,r1
        mov     dph,r2
        ljmp    c51_lldcode

        .org    0x0e6f
f_0e6f:
        cjne    r3,#0x01,l_0e79
        mov     dpl,r1
        mov     dph,r2
        ljmp    c51_lstxdata
l_0e79:
        jnc     l_0e80
        mov     a,r1
        mov     r0,a
        ljmp    l_0f92
l_0e80:
        cjne    r3,#0xfe,l_0e88
        mov     a,r1
        mov     r0,a
        ljmp    l_0f9e
l_0e88:
        ret

        .org    0x0e89
c51_lstxdata:
        mov     a,r4
        movx    @dptr,a
        inc     dptr
        mov     a,r5
        movx    @dptr,a
        inc     dptr
        mov     a,r6
        movx    @dptr,a
        inc     dptr
        mov     a,r7
        movx    @dptr,a
        ret

; 呼び出しの直後にある4バイトの定数を@dptrに書く。
        .org    0x0e95
c51_lstkxdata:
        mov     r0,dpl
        mov     b,dph
        pop     dph
        pop     dpl
        lcall   f_0eac
        lcall   f_0eac
        lcall   f_0eac
        lcall   f_0eac
        clr     a
        jmp     @a+dptr

        .org    0x0eac
f_0eac:
        clr     a
        movc    a,@a+dptr
        inc     dptr
        xch     a,dph
        xch     a,b
        xch     a,dph
        xch     a,r0
        xch     a,dpl
        xch     a,r0
        movx    @dptr,a
        inc     dptr
        xch     a,dph
        xch     a,b
        xch     a,dph
        xch     a,r0
        xch     a,dpl
        xch     a,r0
        ret

        .org    0x0ec6
c51_offxadd:
        mul     ab
        add     a,dpl
        mov     dpl,a
        mov     a,b
        addc    a,dph
        mov     dph,a
        ret

; 呼び出しの直後にある表(飛び先2バイト+値1バイト)で分岐する。
        .org    0x0ed2
c51_ccase:
        pop     dph
        pop     dpl
        mov     r0,a
l_0ed7:
        clr     a
        movc    a,@a+dptr
        jnz     l_0eed
        mov     a,#0x01
        movc    a,@a+dptr
        jnz     l_0eed
        inc     dptr
        inc     dptr
l_0ee2:
        movc    a,@a+dptr
        mov     r0,a
        mov     a,#0x01
        movc    a,@a+dptr
        mov     dpl,a
        mov     dph,r0
        clr     a
        jmp     @a+dptr
l_0eed:
        mov     a,#0x02
        movc    a,@a+dptr
        xrl     a,r0
        jz      l_0ee2
        inc     dptr
        inc     dptr
        inc     dptr
        sjmp    l_0ed7

; 呼び出しの直後にある表(飛び先2バイト+値4バイト)で分岐する。
        .org    0x0ef8
c51_lcase:
        pop     dph
        pop     dpl
l_0efc:
        clr     a
        movc    a,@a+dptr
        jnz     l_0f12
        mov     a,#0x01
        movc    a,@a+dptr
        jnz     l_0f12
        inc     dptr
        inc     dptr
l_0f07:
        movc    a,@a+dptr
        mov     r0,a
        mov     a,#0x01
        movc    a,@a+dptr
        mov     dpl,a
        mov     dph,r0
        clr     a
        jmp     @a+dptr
l_0f12:
        mov     a,#0x02
        movc    a,@a+dptr
        xrl     a,r4
        jnz     l_0f2a
        mov     a,#0x03
        movc    a,@a+dptr
        xrl     a,r5
        jnz     l_0f2a
        mov     a,#0x04
        movc    a,@a+dptr
        xrl     a,r6
        jnz     l_0f2a
        mov     a,#0x05
        movc    a,@a+dptr
        xrl     a,r7
        jz      l_0f07
l_0f2a:
        inc     dptr
        inc     dptr
        inc     dptr
        inc     dptr
        inc     dptr
        inc     dptr
        sjmp    l_0efc

        .org    0x0f32
c51_memset:
        mov     a,r7
        orl     a,r6
        jz      l_0f48
        mov     a,r7
        jz      l_0f3a
        inc     r6
l_0f3a:
        mov     a,r5
        cjne    r3,#0x01,l_0f49
        mov     dpl,r1
        mov     dph,r2
l_0f42:
        movx    @dptr,a
        inc     dptr
        djnz    r7,l_0f42
        djnz    r6,l_0f42
l_0f48:
        ret
l_0f49:
        mov     b,r1
        jnc     l_0f54
l_0f4d:
        mov     @r1,a
        inc     r1
        djnz    r7,l_0f4d
        mov     r1,b
l_0f53:
        ret
l_0f54:
        cjne    r3,#0xfe,l_0f53
l_0f57:
        movx    @r1,a
        inc     r1
        djnz    r7,l_0f57
        mov     r1,b
        ret
l_0f5e:
        mov     a,@r0
        mov     r4,a
        inc     r0
        mov     a,@r0
        mov     r5,a
        inc     r0
        mov     a,@r0
        mov     r6,a
        inc     r0
        mov     a,@r0
        mov     r7,a
        ret
c51_lldxdata:
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        ret
l_0f76:
        movx    a,@r0
        mov     r4,a
        inc     r0
        movx    a,@r0
        mov     r5,a
        inc     r0
        movx    a,@r0
        mov     r6,a
        inc     r0
        movx    a,@r0
        mov     r7,a
        ret
c51_lldcode:
        clr     a
        movc    a,@a+dptr
        mov     r4,a
        mov     a,#0x01
        movc    a,@a+dptr
        mov     r5,a
        mov     a,#0x02
        movc    a,@a+dptr
        mov     r6,a
        mov     a,#0x03
        movc    a,@a+dptr
        mov     r7,a
        ret
l_0f92:
        mov     a,r4
        mov     @r0,a
        inc     r0
        mov     a,r5
        mov     @r0,a
        inc     r0
        mov     a,r6
        mov     @r0,a
        inc     r0
        mov     a,r7
        mov     @r0,a
        ret
l_0f9e:
        mov     a,r4
        movx    @r0,a
        inc     r0
        mov     a,r5
        movx    @r0,a
        inc     r0
        mov     a,r6
        movx    @r0,a
        inc     r0
        mov     a,r7
        movx    @r0,a
        ret

        .org    0x0faa
f_0faa:
        mov     r0,a
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        add     a,b
        movx    @dptr,a
        mov     a,dpl
        dec     dpl
        jnz     l_0fbc
        dec     dph
l_0fbc:
        movx    a,@dptr
        mov     r2,a
        addc    a,r0
        movx    @dptr,a
        ret

        .org    0x0fc1
c51_pstxdata:
        mov     a,r3
        movx    @dptr,a
        inc     dptr
        mov     a,r2
        movx    @dptr,a
        inc     dptr
        mov     a,r1
        movx    @dptr,a
        ret

        .org    0x0fca
f_0fca:
        clr     a
        mov     r5,a
        mov     a,r7
        dec     a
        jz      l_0fe9
        inc     a
        jnz     l_0ffd
        mov     dptr,#0xf267
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0xf265
        movx    a,@dptr
        orl     a,r7
        mov     r7,a
        mov     dptr,#0xf269
        movx    a,@dptr
        orl     a,r7
        jz      l_0ffd
        mov     r5,#0x01
        sjmp    l_0ffd
l_0fe9:
        mov     dptr,#0xf367
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0xf365
        movx    a,@dptr
        orl     a,r7
        mov     r7,a
        mov     dptr,#0xf369
        movx    a,@dptr
        orl     a,r7
        jz      l_0ffd
        mov     r5,#0x01
l_0ffd:
        mov     r7,ar5
        ret

        .org    0x1000
t_1000:
        .db     0x00
t_1001:
        .db     0x00
t_1002:
        .db     0x01
t_1003:
        .db     0x24
t_1004:
        .db     0x08,0x31

        .org    0x1006
f_1006:
        mov     dptr,#0x0529
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0x052b
        mov     a,r3
        movx    @dptr,a
        mov     dptr,#0x052a
        mov     a,r5
        movx    @dptr,a
        mov     r7,a
        mov     r6,#0x00
        mov     r3,#0x03
        mov     r2,#0x00
        clr     a
        mov     r5,a
        mov     r4,a
        lcall   f_aeaf
        mov     dptr,#0x052a
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0x0529
        movx    a,@dptr
        mov     b,#0x80
        mul     ab
        add     a,#0xe0
        mov     r1,a
        mov     a,#0x08
        addc    a,b
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     b,#0x12
        mul     ab
        add     a,r1
        mov     r1,a
        mov     a,r2
        addc    a,b
        mov     r2,a
        mov     dptr,#0x0533
        mov     a,#0x01
        movx    @dptr,a
        inc     dptr
        mov     a,r2
        movx    @dptr,a
        inc     dptr
        mov     a,r1
        movx    @dptr,a
        mov     dptr,#0x052c
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        clr     a
        mov     b,a
        lcall   f_0d94
        mov     dptr,#0x0529
        movx    a,@dptr
        mov     r7,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        mov     dptr,#0x053b
        mov     a,#0x01
        movx    @dptr,a
        inc     dptr
        mov     a,#0x05
        movx    @dptr,a
        inc     dptr
        mov     a,#0x32
        movx    @dptr,a
        mov     r3,#0x01
        mov     r2,#0x05
        mov     r1,#0x31
        lcall   f_8468
        mov     dptr,#0x0531
        movx    a,@dptr
        jz      l_1088
        ljmp    l_1394
l_1088:
        mov     dptr,#0x052b
        movx    a,@dptr
        cjne    a,#0x0e,l_108f
l_108f:
        jc      l_1094
        ljmp    l_1391
l_1094:
        mov     dptr,#jt_109b
        mov     r0,a
        add     a,r0
        add     a,r0
        jmp     @a+dptr
jt_109b:
        ljmp    l_10c5
        ljmp    l_10e1
        ljmp    l_111f
        ljmp    l_114e
        ljmp    l_118c
        ljmp    l_11bb
        ljmp    l_11f2
        ljmp    l_122f
        ljmp    l_126f
        ljmp    l_12b1
        ljmp    l_12f1
        ljmp    l_132e
        ljmp    l_134e
        ljmp    l_136e
l_10c5:
        mov     dptr,#0x0533
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x0001
        lcall   c51_cldoptr
        mov     r6,a
        lcall   c51_cldptr
        mov     r4,#0x00
        add     a,#0x00
        ljmp    l_12ac
l_10e1:
        mov     dptr,#0x0533
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x0004
        lcall   c51_cldoptr
        anl     a,#0xf0
        mov     r7,a
        mov     dptr,#0x052f
        clr     a
        movx    @dptr,a
        inc     dptr
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0x0002
        lcall   c51_cldoptr
        mov     r5,a
        mov     r4,#0x00
        mov     dptr,#0x0530
        movx    a,@dptr
        swap    a
        mov     r0,a
        anl     a,#0x0f
        xch     a,r0
        xrl     a,r0
        mov     r7,a
        mov     dptr,#0x052f
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        orl     a,r0
        mov     r6,a
        mov     a,r7
        add     a,r5
        ljmp    l_12ac
l_111f:
        mov     dptr,#0x0533
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x0004
        lcall   c51_cldoptr
        anl     a,#0x0f
        mov     r7,a
        mov     dptr,#0x052f
        clr     a
        movx    @dptr,a
        inc     dptr
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0x0003
        lcall   c51_cldoptr
        mov     r5,a
        mov     r4,#0x00
        mov     dptr,#0x0530
        movx    a,@dptr
        mov     r6,a
        clr     a
        add     a,r5
        ljmp    l_12ac
l_114e:
        mov     dptr,#0x0533
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x0007
        lcall   c51_cldoptr
        anl     a,#0xf0
        mov     r7,a
        mov     dptr,#0x052f
        clr     a
        movx    @dptr,a
        inc     dptr
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0x0005
        lcall   c51_cldoptr
        mov     r5,a
        mov     r4,#0x00
        mov     dptr,#0x0530
        movx    a,@dptr
        swap    a
        mov     r0,a
        anl     a,#0x0f
        xch     a,r0
        xrl     a,r0
        mov     r7,a
        mov     dptr,#0x052f
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        orl     a,r0
        mov     r6,a
        mov     a,r7
        add     a,r5
        ljmp    l_12ac
l_118c:
        mov     dptr,#0x0533
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x0007
        lcall   c51_cldoptr
        anl     a,#0x0f
        mov     r7,a
        mov     dptr,#0x052f
        clr     a
        movx    @dptr,a
        inc     dptr
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0x0006
        lcall   c51_cldoptr
        mov     r5,a
        mov     r4,#0x00
        mov     dptr,#0x0530
        movx    a,@dptr
        mov     r6,a
        clr     a
        add     a,r5
        ljmp    l_12ac
l_11bb:
        mov     dptr,#0x0533
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x000b
        lcall   c51_cldoptr
        anl     a,#0xc0
        mov     r7,a
        mov     dptr,#0x052f
        clr     a
        movx    @dptr,a
        inc     dptr
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0x0008
        lcall   c51_cldoptr
        mov     r5,a
        mov     r4,#0x00
        mov     dptr,#0x052f
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r0,#0x02
l_11e9:
        clr     c
        rlc     a
        xch     a,r6
        rlc     a
        xch     a,r6
        djnz    r0,l_11e9
        sjmp    l_1268
l_11f2:
        mov     dptr,#0x0533
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x000b
        lcall   c51_cldoptr
        anl     a,#0x30
        mov     r7,a
        mov     dptr,#0x052f
        clr     a
        movx    @dptr,a
        inc     dptr
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0x0009
        lcall   c51_cldoptr
        mov     r5,a
        mov     r4,#0x00
        mov     dptr,#0x0530
        movx    a,@dptr
        swap    a
        mov     r0,a
        anl     a,#0x0f
        xch     a,r0
        xrl     a,r0
        mov     r7,a
        mov     dptr,#0x052f
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        orl     a,r0
        mov     r6,a
        mov     a,r7
        add     a,r5
        sjmp    l_12ac
l_122f:
        mov     dptr,#0x0533
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x000b
        lcall   c51_cldoptr
        anl     a,#0x0c
        mov     r7,a
        mov     dptr,#0x052f
        clr     a
        movx    @dptr,a
        inc     dptr
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0x000a
        lcall   c51_cldoptr
        mov     r7,a
        swap    a
        anl     a,#0x0f
        mov     r5,a
        mov     r4,#0x00
        mov     dptr,#0x052f
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r0,#0x02
l_1261:
        clr     c
        rlc     a
        xch     a,r6
        rlc     a
        xch     a,r6
        djnz    r0,l_1261
l_1268:
        add     a,r5
        mov     r7,a
        mov     a,r6
        addc    a,r4
        ljmp    l_1320
l_126f:
        mov     dptr,#0x0533
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x000b
        lcall   c51_cldoptr
        anl     a,#0x03
        mov     r7,a
        mov     dptr,#0x052f
        clr     a
        movx    @dptr,a
        inc     dptr
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0x000a
        lcall   c51_cldoptr
        anl     a,#0x0f
        mov     r5,a
        mov     r4,#0x00
        mov     dptr,#0x0530
        movx    a,@dptr
        swap    a
        mov     r0,a
        anl     a,#0x0f
        xch     a,r0
        xrl     a,r0
        mov     r7,a
        mov     dptr,#0x052f
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        orl     a,r0
        mov     r6,a
        mov     a,r7
        add     a,r5
l_12ac:
        mov     r7,a
        mov     a,r4
        addc    a,r6
        sjmp    l_1320
l_12b1:
        mov     dptr,#0x0533
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x000e
        lcall   c51_cldoptr
        anl     a,#0xf0
        mov     r7,a
        mov     dptr,#0x052f
        clr     a
        movx    @dptr,a
        inc     dptr
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0x000c
        lcall   c51_cldoptr
        mov     r5,a
        mov     r4,#0x00
        mov     dptr,#0x0530
        movx    a,@dptr
        swap    a
        mov     r0,a
        anl     a,#0x0f
        xch     a,r0
        xrl     a,r0
        mov     r7,a
        mov     dptr,#0x052f
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        orl     a,r0
        mov     r6,a
        mov     a,r7
        add     a,r5
        mov     r7,a
        mov     a,r4
        addc    a,r6
        sjmp    l_1320
l_12f1:
        mov     dptr,#0x0533
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x000e
        lcall   c51_cldoptr
        anl     a,#0x0f
        mov     r7,a
        mov     dptr,#0x052f
        clr     a
        movx    @dptr,a
        inc     dptr
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0x000d
        lcall   c51_cldoptr
        mov     r5,a
        mov     r4,#0x00
        mov     dptr,#0x0530
        movx    a,@dptr
        mov     r6,a
        clr     a
        add     a,r5
        mov     r7,a
        mov     a,r4
        addc    a,r6
l_1320:
        mov     r1,a
        mov     dptr,#0x052c
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        xch     a,r1
        sjmp    l_138c
l_132e:
        mov     dptr,#0x0533
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x000f
        lcall   c51_cldoptr
        mov     r7,a
        mov     dptr,#0x052c
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        clr     a
        sjmp    l_138c
l_134e:
        mov     dptr,#0x0533
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x0010
        lcall   c51_cldoptr
        mov     r7,a
        mov     dptr,#0x052c
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        clr     a
        sjmp    l_138c
l_136e:
        mov     dptr,#0x0533
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x0011
        lcall   c51_cldoptr
        mov     r7,a
        mov     dptr,#0x052c
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        clr     a
l_138c:
        mov     b,r7
        lcall   f_0d94
l_1391:
        mov     r7,#0x00
        ret
l_1394:
        mov     r7,#0x01
        ret

; 出力の映像タイミングをデバッグ出力に書く。
        .org    0x1397
tx_print_timing:
        mov     dptr,#0x04f8
        mov     a,r7
        movx    @dptr,a
        mov     r3,a
        inc     dptr
        lcall   c51_lstkxdata
        .db     0x00,0x00,0x00,0x00
        mov     dptr,#0x04fd
        lcall   c51_lstkxdata
        .db     0x00,0x00,0x00,0x00
        mov     dptr,#0x0501
        lcall   c51_lstkxdata
        .db     0x00,0x00,0x00,0x00
        mov     dptr,#0x0505
        lcall   c51_lstkxdata
        .db     0x00,0x00,0x00,0x00
        mov     dptr,#0x0509
        lcall   c51_lstkxdata
        .db     0x00,0x00,0x00,0x00
        mov     dptr,#0x050d
        lcall   c51_lstkxdata
        .db     0x00,0x00,0x00,0x00
        mov     dptr,#0x0511
        lcall   c51_lstkxdata
        .db     0x00,0x00,0x00,0x00
        mov     dptr,#0x0515
        lcall   c51_lstkxdata
        .db     0x00,0x00,0x00,0x00
        mov     dptr,#0x0519
        lcall   c51_lstkxdata
        .db     0x00,0x00,0x00,0x00
        mov     dptr,#0x051d
        lcall   c51_lstkxdata
        .db     0x00,0x00,0x00,0x00
        mov     a,r3
        dec     a
        jnz     l_1406
        ljmp    l_14f8
l_1406:
        inc     a
        jz      l_140c
        ljmp    l_1709
l_140c:
        mov     dptr,#0xe631
        movx    a,@dptr
        mov     r6,a
        mov     dptr,#0xe632
        movx    a,@dptr
        mov     r4,#0x00
        add     a,#0x00
        mov     r7,a
        mov     a,r4
        addc    a,r6
        mov     r6,a
        clr     a
        mov     r5,a
        mov     dptr,#0x04f9
        lcall   c51_lstxdata
        mov     dptr,#0xe638
        movx    a,@dptr
        mov     r6,a
        mov     dptr,#0xe639
        movx    a,@dptr
        mov     r4,#0x00
        add     a,#0x00
        mov     r7,a
        mov     a,r4
        addc    a,r6
        mov     r6,a
        clr     a
        mov     r5,a
        mov     dptr,#0x04fd
        lcall   c51_lstxdata
        mov     dptr,#0xe63a
        movx    a,@dptr
        mov     r6,a
        mov     dptr,#0xe63b
        movx    a,@dptr
        mov     r4,#0x00
        add     a,#0x00
        mov     r7,a
        mov     a,r4
        addc    a,r6
        mov     r6,a
        clr     a
        mov     r5,a
        mov     dptr,#0x0501
        lcall   c51_lstxdata
        mov     dptr,#0xe640
        movx    a,@dptr
        mov     r6,a
        mov     dptr,#0xe641
        movx    a,@dptr
        mov     r4,#0x00
        add     a,#0x00
        mov     r7,a
        mov     a,r4
        addc    a,r6
        mov     r6,a
        clr     a
        mov     r5,a
        mov     dptr,#0x0509
        lcall   c51_lstxdata
        mov     dptr,#0xe644
        movx    a,@dptr
        mov     r6,a
        mov     dptr,#0xe645
        movx    a,@dptr
        mov     r4,#0x00
        add     a,#0x00
        mov     r7,a
        mov     a,r4
        addc    a,r6
        mov     r6,a
        clr     a
        mov     r5,a
        mov     dptr,#0x0505
        lcall   c51_lstxdata
        mov     dptr,#0xe633
        movx    a,@dptr
        mov     r6,a
        mov     dptr,#0xe634
        movx    a,@dptr
        mov     r4,#0x00
        add     a,#0x00
        mov     r7,a
        mov     a,r4
        addc    a,r6
        mov     r6,a
        clr     a
        mov     r5,a
        mov     dptr,#0x050d
        lcall   c51_lstxdata
        mov     dptr,#0xe63c
        movx    a,@dptr
        mov     r6,a
        mov     dptr,#0xe63d
        movx    a,@dptr
        mov     r4,#0x00
        add     a,#0x00
        mov     r7,a
        mov     a,r4
        addc    a,r6
        mov     r6,a
        clr     a
        mov     r5,a
        mov     dptr,#0x0511
        lcall   c51_lstxdata
        mov     dptr,#0xe63e
        movx    a,@dptr
        mov     r6,a
        mov     dptr,#0xe63f
        movx    a,@dptr
        mov     r4,#0x00
        add     a,#0x00
        mov     r7,a
        mov     a,r4
        addc    a,r6
        mov     r6,a
        clr     a
        mov     r5,a
        mov     dptr,#0x0515
        lcall   c51_lstxdata
        mov     dptr,#0xe642
        movx    a,@dptr
        mov     r6,a
        mov     dptr,#0xe643
        movx    a,@dptr
        mov     r4,#0x00
        add     a,#0x00
        mov     r7,a
        mov     a,r4
        addc    a,r6
        mov     r6,a
        clr     a
        mov     r5,a
        mov     dptr,#0x051d
        lcall   c51_lstxdata
        mov     dptr,#0xe646
        movx    a,@dptr
        mov     r6,a
        mov     dptr,#0xe647
        ljmp    l_15e1
l_14f8:
        mov     dptr,#0xe681
        movx    a,@dptr
        mov     r6,a
        mov     dptr,#0xe682
        movx    a,@dptr
        mov     r4,#0x00
        add     a,#0x00
        mov     r7,a
        mov     a,r4
        addc    a,r6
        mov     r6,a
        clr     a
        mov     r5,a
        mov     dptr,#0x04f9
        lcall   c51_lstxdata
        mov     dptr,#0xe688
        movx    a,@dptr
        mov     r6,a
        mov     dptr,#0xe689
        movx    a,@dptr
        mov     r4,#0x00
        add     a,#0x00
        mov     r7,a
        mov     a,r4
        addc    a,r6
        mov     r6,a
        clr     a
        mov     r5,a
        mov     dptr,#0x04fd
        lcall   c51_lstxdata
        mov     dptr,#0xe68a
        movx    a,@dptr
        mov     r6,a
        mov     dptr,#0xe68b
        movx    a,@dptr
        mov     r4,#0x00
        add     a,#0x00
        mov     r7,a
        mov     a,r4
        addc    a,r6
        mov     r6,a
        clr     a
        mov     r5,a
        mov     dptr,#0x0501
        lcall   c51_lstxdata
        mov     dptr,#0xe690
        movx    a,@dptr
        mov     r6,a
        mov     dptr,#0xe691
        movx    a,@dptr
        mov     r4,#0x00
        add     a,#0x00
        mov     r7,a
        mov     a,r4
        addc    a,r6
        mov     r6,a
        clr     a
        mov     r5,a
        mov     dptr,#0x0509
        lcall   c51_lstxdata
        mov     dptr,#0xe694
        movx    a,@dptr
        mov     r6,a
        mov     dptr,#0xe695
        movx    a,@dptr
        mov     r4,#0x00
        add     a,#0x00
        mov     r7,a
        mov     a,r4
        addc    a,r6
        mov     r6,a
        clr     a
        mov     r5,a
        mov     dptr,#0x0505
        lcall   c51_lstxdata
        mov     dptr,#0xe683
        movx    a,@dptr
        mov     r6,a
        mov     dptr,#0xe684
        movx    a,@dptr
        mov     r4,#0x00
        add     a,#0x00
        mov     r7,a
        mov     a,r4
        addc    a,r6
        mov     r6,a
        clr     a
        mov     r5,a
        mov     dptr,#0x050d
        lcall   c51_lstxdata
        mov     dptr,#0xe68c
        movx    a,@dptr
        mov     r6,a
        mov     dptr,#0xe68d
        movx    a,@dptr
        mov     r4,#0x00
        add     a,#0x00
        mov     r7,a
        mov     a,r4
        addc    a,r6
        mov     r6,a
        clr     a
        mov     r5,a
        mov     dptr,#0x0511
        lcall   c51_lstxdata
        mov     dptr,#0xe68e
        movx    a,@dptr
        mov     r6,a
        mov     dptr,#0xe68f
        movx    a,@dptr
        mov     r4,#0x00
        add     a,#0x00
        mov     r7,a
        mov     a,r4
        addc    a,r6
        mov     r6,a
        clr     a
        mov     r5,a
        mov     dptr,#0x0515
        lcall   c51_lstxdata
        mov     dptr,#0xe692
        movx    a,@dptr
        mov     r6,a
        mov     dptr,#0xe693
        movx    a,@dptr
        mov     r4,#0x00
        add     a,#0x00
        mov     r7,a
        mov     a,r4
        addc    a,r6
        mov     r6,a
        clr     a
        mov     r5,a
        mov     dptr,#0x051d
        lcall   c51_lstxdata
        mov     dptr,#0xe696
        movx    a,@dptr
        mov     r6,a
        mov     dptr,#0xe697
l_15e1:
        movx    a,@dptr
        mov     r4,#0x00
        add     a,#0x00
        mov     r7,a
        mov     a,r4
        addc    a,r6
        mov     r6,a
        clr     a
        mov     r5,a
        mov     dptr,#0x0519
        lcall   c51_lstxdata
        mov     dptr,#0x04f8
        movx    a,@dptr
        mov     dptr,#0x0524
        movx    @dptr,a
        clr     a
        mov     r7,#0x02
        mov     r6,a
        mov     r5,a
        mov     r4,a
        mov     dptr,#0x04f9
        movx    a,@dptr
        mov     r0,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r3,a
        lcall   f_0db3
        mov     dptr,#0x0525
        lcall   c51_lstxdata
        clr     a
        mov     r7,#0x02
        mov     r6,a
        mov     r5,a
        mov     r4,a
        mov     dptr,#0x04fd
        movx    a,@dptr
        mov     r0,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r3,a
        lcall   f_0db3
        mov     dptr,#0x0529
        lcall   c51_lstxdata
        clr     a
        mov     r7,#0x02
        mov     r6,a
        mov     r5,a
        mov     r4,a
        mov     dptr,#0x0501
        movx    a,@dptr
        mov     r0,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r3,a
        lcall   f_0db3
        mov     dptr,#0x052d
        lcall   c51_lstxdata
        clr     a
        mov     r7,#0x02
        mov     r6,a
        mov     r5,a
        mov     r4,a
        mov     dptr,#0x0509
        movx    a,@dptr
        mov     r0,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r3,a
        lcall   f_0db3
        mov     dptr,#0x0531
        lcall   c51_lstxdata
        clr     a
        mov     r7,#0x02
        mov     r6,a
        mov     r5,a
        mov     r4,a
        mov     dptr,#0x0505
        movx    a,@dptr
        mov     r0,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r3,a
        lcall   f_0db3
        mov     dptr,#0x0535
        lcall   c51_lstxdata
        mov     r3,#0xff
        mov     r2,#>s_2718
        mov     r1,#<s_2718             ; "TX%bx:hs=%ld hbp=%ld hfp=%ld htotal=%ld hact=%ld"
        lcall   printf_verbose
        mov     r3,#0xff
        mov     r2,#>s_274b
        mov     r1,#<s_274b             ; "TX%bx:vs=%ld vbp=%ld vfp=%ld vtotal=%ld vact=%ld"
        mov     dptr,#0x04f8
        movx    a,@dptr
        mov     dptr,#0x0524
        movx    @dptr,a
        mov     dptr,#0x050d
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0525
        lcall   c51_lstxdata
        mov     dptr,#0x0511
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0529
        lcall   c51_lstxdata
        mov     dptr,#0x0515
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x052d
        lcall   c51_lstxdata
        mov     dptr,#0x051d
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0531
        lcall   c51_lstxdata
        mov     dptr,#0x0519
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0535
        lcall   c51_lstxdata
        lcall   printf_verbose
l_1709:
        ret
l_170a:
        mov     dptr,#0x0501
        mov     a,r5
        movx    @dptr,a
        mov     a,r7
        dec     a
        jnz     l_1716
        ljmp    l_17fb
l_1716:
        dec     a
        jnz     l_171c
        ljmp    l_18cd
l_171c:
        dec     a
        jnz     l_1722
        ljmp    l_199f
l_1722:
        add     a,#0x03
        jz      l_1729
        ljmp    l_1a70
l_1729:
        mov     dptr,#0x0501
        movx    a,@dptr
        xrl     a,#0x01
        jz      l_1734
        ljmp    l_17bd
l_1734:
        mov     dptr,#0xf046
        movx    a,@dptr
        anl     a,#0x3f
        movx    @dptr,a
        mov     dptr,#0xe217
        movx    a,@dptr
        orl     a,#0x80
        movx    @dptr,a
        mov     dptr,#0xe210
        movx    a,@dptr
        orl     a,#0x04
        movx    @dptr,a
        mov     r7,#0x01
        mov     r6,#0x00
        lcall   delay_ms
        mov     dptr,#0xe210
        movx    a,@dptr
        orl     a,#0x80
        movx    @dptr,a
        mov     dptr,#0xe235
        movx    a,@dptr
        anl     a,#0xf7
        movx    @dptr,a
        mov     r7,#0x01
        mov     r6,#0x00
        lcall   delay_ms
        mov     dptr,#0xe210
        movx    a,@dptr
        orl     a,#0x40
        movx    @dptr,a
        mov     dptr,#0xe217
        movx    a,@dptr
        orl     a,#0x40
        movx    @dptr,a
        mov     dptr,#0xe235
        movx    a,@dptr
        anl     a,#0xfb
        movx    @dptr,a
        mov     r7,#0x01
        mov     r6,#0x00
        lcall   delay_ms
        mov     dptr,#0xe210
        movx    a,@dptr
        orl     a,#0x20
        movx    @dptr,a
        mov     dptr,#0xe217
        movx    a,@dptr
        orl     a,#0x20
        movx    @dptr,a
        mov     dptr,#0xe235
        movx    a,@dptr
        anl     a,#0xfd
        movx    @dptr,a
        mov     r7,#0x01
        mov     r6,#0x00
        lcall   delay_ms
        mov     dptr,#0xe210
        movx    a,@dptr
        orl     a,#0x10
        movx    @dptr,a
        mov     dptr,#0xe217
        movx    a,@dptr
        orl     a,#0x10
        movx    @dptr,a
        mov     dptr,#0xe235
        movx    a,@dptr
        anl     a,#0xfe
        movx    @dptr,a
        mov     dptr,#0xe3b0
        movx    a,@dptr
        orl     a,#0x80
        movx    @dptr,a
        orl     a,#0x40
        movx    @dptr,a
        ret
l_17bd:
        mov     dptr,#0xe3b0
        movx    a,@dptr
        orl     a,#0x80
        movx    @dptr,a
        anl     a,#0xbf
        movx    @dptr,a
        mov     dptr,#0xf046
        movx    a,@dptr
        orl     a,#0x80
        movx    @dptr,a
        anl     a,#0xbf
        movx    @dptr,a
        mov     dptr,#0xe210
        movx    a,@dptr
        anl     a,#0xfb
        movx    @dptr,a
        anl     a,#0x0f
        movx    @dptr,a
        mov     dptr,#0xe217
        movx    a,@dptr
        anl     a,#0x0f
        movx    @dptr,a
        mov     dptr,#0xe235
        movx    a,@dptr
        orl     a,#0x0f
        movx    @dptr,a
        clr     a
        mov     dptr,#0xe231
        movx    @dptr,a
        mov     dptr,#0xe232
        movx    @dptr,a
        mov     dptr,#0xe233
        movx    @dptr,a
        mov     dptr,#0xe234
        movx    @dptr,a
        ret
l_17fb:
        mov     dptr,#0x0501
        movx    a,@dptr
        xrl     a,#0x01
        jz      l_1806
        ljmp    l_188f
l_1806:
        mov     dptr,#0xf046
        movx    a,@dptr
        anl     a,#0xcf
        movx    @dptr,a
        mov     dptr,#0xe21f
        movx    a,@dptr
        orl     a,#0x80
        movx    @dptr,a
        mov     dptr,#0xe218
        movx    a,@dptr
        orl     a,#0x04
        movx    @dptr,a
        mov     r7,#0x01
        mov     r6,#0x00
        lcall   delay_ms
        mov     dptr,#0xe218
        movx    a,@dptr
        orl     a,#0x80
        movx    @dptr,a
        mov     dptr,#0xe23d
        movx    a,@dptr
        anl     a,#0xf7
        movx    @dptr,a
        mov     r7,#0x01
        mov     r6,#0x00
        lcall   delay_ms
        mov     dptr,#0xe218
        movx    a,@dptr
        orl     a,#0x40
        movx    @dptr,a
        mov     dptr,#0xe21f
        movx    a,@dptr
        orl     a,#0x40
        movx    @dptr,a
        mov     dptr,#0xe23d
        movx    a,@dptr
        anl     a,#0xfb
        movx    @dptr,a
        mov     r7,#0x01
        mov     r6,#0x00
        lcall   delay_ms
        mov     dptr,#0xe218
        movx    a,@dptr
        orl     a,#0x20
        movx    @dptr,a
        mov     dptr,#0xe21f
        movx    a,@dptr
        orl     a,#0x20
        movx    @dptr,a
        mov     dptr,#0xe23d
        movx    a,@dptr
        anl     a,#0xfd
        movx    @dptr,a
        mov     r7,#0x01
        mov     r6,#0x00
        lcall   delay_ms
        mov     dptr,#0xe218
        movx    a,@dptr
        orl     a,#0x10
        movx    @dptr,a
        mov     dptr,#0xe21f
        movx    a,@dptr
        orl     a,#0x10
        movx    @dptr,a
        mov     dptr,#0xe23d
        movx    a,@dptr
        anl     a,#0xfe
        movx    @dptr,a
        mov     dptr,#0xe3b0
        movx    a,@dptr
        orl     a,#0x20
        movx    @dptr,a
        orl     a,#0x10
        movx    @dptr,a
        ret
l_188f:
        mov     dptr,#0xe3b0
        movx    a,@dptr
        orl     a,#0x20
        movx    @dptr,a
        anl     a,#0xef
        movx    @dptr,a
        mov     dptr,#0xf046
        movx    a,@dptr
        orl     a,#0x20
        movx    @dptr,a
        anl     a,#0xef
        movx    @dptr,a
        mov     dptr,#0xe218
        movx    a,@dptr
        anl     a,#0xfb
        movx    @dptr,a
        anl     a,#0x0f
        movx    @dptr,a
        mov     dptr,#0xe21f
        movx    a,@dptr
        anl     a,#0x0f
        movx    @dptr,a
        mov     dptr,#0xe23d
        movx    a,@dptr
        orl     a,#0x0f
        movx    @dptr,a
        clr     a
        mov     dptr,#0xe239
        movx    @dptr,a
        mov     dptr,#0xe23a
        movx    @dptr,a
        mov     dptr,#0xe23b
        movx    @dptr,a
        mov     dptr,#0xe23c
        movx    @dptr,a
        ret
l_18cd:
        mov     dptr,#0x0501
        movx    a,@dptr
        xrl     a,#0x01
        jz      l_18d8
        ljmp    l_1961
l_18d8:
        mov     dptr,#0xf046
        movx    a,@dptr
        anl     a,#0xf3
        movx    @dptr,a
        mov     dptr,#0xe227
        movx    a,@dptr
        orl     a,#0x80
        movx    @dptr,a
        mov     dptr,#0xe220
        movx    a,@dptr
        orl     a,#0x04
        movx    @dptr,a
        mov     r7,#0x01
        mov     r6,#0x00
        lcall   delay_ms
        mov     dptr,#0xe220
        movx    a,@dptr
        orl     a,#0x80
        movx    @dptr,a
        mov     dptr,#0xe245
        movx    a,@dptr
        anl     a,#0xf7
        movx    @dptr,a
        mov     r7,#0x01
        mov     r6,#0x00
        lcall   delay_ms
        mov     dptr,#0xe220
        movx    a,@dptr
        orl     a,#0x40
        movx    @dptr,a
        mov     dptr,#0xe227
        movx    a,@dptr
        orl     a,#0x40
        movx    @dptr,a
        mov     dptr,#0xe245
        movx    a,@dptr
        anl     a,#0xfb
        movx    @dptr,a
        mov     r7,#0x01
        mov     r6,#0x00
        lcall   delay_ms
        mov     dptr,#0xe220
        movx    a,@dptr
        orl     a,#0x20
        movx    @dptr,a
        mov     dptr,#0xe227
        movx    a,@dptr
        orl     a,#0x20
        movx    @dptr,a
        mov     dptr,#0xe245
        movx    a,@dptr
        anl     a,#0xfd
        movx    @dptr,a
        mov     r7,#0x01
        mov     r6,#0x00
        lcall   delay_ms
        mov     dptr,#0xe220
        movx    a,@dptr
        orl     a,#0x10
        movx    @dptr,a
        mov     dptr,#0xe227
        movx    a,@dptr
        orl     a,#0x10
        movx    @dptr,a
        mov     dptr,#0xe245
        movx    a,@dptr
        anl     a,#0xfe
        movx    @dptr,a
        mov     dptr,#0xe3b0
        movx    a,@dptr
        orl     a,#0x08
        movx    @dptr,a
        orl     a,#0x04
        movx    @dptr,a
        ret
l_1961:
        mov     dptr,#0xe3b0
        movx    a,@dptr
        orl     a,#0x08
        movx    @dptr,a
        anl     a,#0xfb
        movx    @dptr,a
        mov     dptr,#0xf046
        movx    a,@dptr
        orl     a,#0x08
        movx    @dptr,a
        anl     a,#0xfb
        movx    @dptr,a
        mov     dptr,#0xe220
        movx    a,@dptr
        anl     a,#0xfb
        movx    @dptr,a
        anl     a,#0x0f
        movx    @dptr,a
        mov     dptr,#0xe227
        movx    a,@dptr
        anl     a,#0x0f
        movx    @dptr,a
        mov     dptr,#0xe245
        movx    a,@dptr
        orl     a,#0x0f
        movx    @dptr,a
        clr     a
        mov     dptr,#0xe241
        movx    @dptr,a
        mov     dptr,#0xe242
        movx    @dptr,a
        mov     dptr,#0xe243
        movx    @dptr,a
        mov     dptr,#0xe244
        movx    @dptr,a
        ret
l_199f:
        mov     dptr,#0x0501
        movx    a,@dptr
        xrl     a,#0x01
        jz      l_19aa
        ljmp    l_1a33
l_19aa:
        mov     dptr,#0xf046
        movx    a,@dptr
        anl     a,#0xfc
        movx    @dptr,a
        mov     dptr,#0xe22f
        movx    a,@dptr
        orl     a,#0x80
        movx    @dptr,a
        mov     dptr,#0xe228
        movx    a,@dptr
        orl     a,#0x04
        movx    @dptr,a
        mov     r7,#0x01
        mov     r6,#0x00
        lcall   delay_ms
        mov     dptr,#0xe228
        movx    a,@dptr
        orl     a,#0x80
        movx    @dptr,a
        mov     dptr,#0xe24d
        movx    a,@dptr
        anl     a,#0xf7
        movx    @dptr,a
        mov     r7,#0x01
        mov     r6,#0x00
        lcall   delay_ms
        mov     dptr,#0xe228
        movx    a,@dptr
        orl     a,#0x40
        movx    @dptr,a
        mov     dptr,#0xe22f
        movx    a,@dptr
        orl     a,#0x40
        movx    @dptr,a
        mov     dptr,#0xe24d
        movx    a,@dptr
        anl     a,#0xfb
        movx    @dptr,a
        mov     r7,#0x01
        mov     r6,#0x00
        lcall   delay_ms
        mov     dptr,#0xe228
        movx    a,@dptr
        orl     a,#0x20
        movx    @dptr,a
        mov     dptr,#0xe22f
        movx    a,@dptr
        orl     a,#0x20
        movx    @dptr,a
        mov     dptr,#0xe24d
        movx    a,@dptr
        anl     a,#0xfd
        movx    @dptr,a
        mov     r7,#0x01
        mov     r6,#0x00
        lcall   delay_ms
        mov     dptr,#0xe228
        movx    a,@dptr
        orl     a,#0x10
        movx    @dptr,a
        mov     dptr,#0xe22f
        movx    a,@dptr
        orl     a,#0x10
        movx    @dptr,a
        mov     dptr,#0xe24d
        movx    a,@dptr
        anl     a,#0xfe
        movx    @dptr,a
        mov     dptr,#0xe3b0
        movx    a,@dptr
        orl     a,#0x02
        movx    @dptr,a
        orl     a,#0x01
        movx    @dptr,a
        ret
l_1a33:
        mov     dptr,#0xe3b0
        movx    a,@dptr
        orl     a,#0x02
        movx    @dptr,a
        anl     a,#0xfe
        movx    @dptr,a
        mov     dptr,#0xf046
        movx    a,@dptr
        orl     a,#0x02
        movx    @dptr,a
        anl     a,#0xfe
        movx    @dptr,a
        mov     dptr,#0xe228
        movx    a,@dptr
        anl     a,#0xfb
        movx    @dptr,a
        anl     a,#0x0f
        movx    @dptr,a
        mov     dptr,#0xe22f
        movx    a,@dptr
        anl     a,#0x0f
        movx    @dptr,a
        mov     dptr,#0xe24d
        movx    a,@dptr
        orl     a,#0x0f
        movx    @dptr,a
        clr     a
        mov     dptr,#0xe249
        movx    @dptr,a
        mov     dptr,#0xe24a
        movx    @dptr,a
        mov     dptr,#0xe24b
        movx    @dptr,a
        mov     dptr,#0xe24c
        movx    @dptr,a
l_1a70:
        ret

        .org    0x1a71
f_1a71:
        mov     a,0x08
        add     a,#<0x0721
        mov     dpl,a
        clr     a
        addc    a,#>0x0721
        mov     dph,a
        movx    a,@dptr
        inc     0x08
l_1a7f:
        ret

        .org    0x1a80
f_1a80:
        mov     dptr,#0x071e
        jnb     0x07,l_1a89
        mov     dptr,#0x0721
l_1a89:
        clr     a
        mov     b,#0x01
        lcall   f_0faa
        ljmp    c51_cldptr
        jb      0x00,l_1a7f
        mov     r7,#0x2e
        setb    0x00
        sjmp    f_1ab4
        mov     a,r7

        .org    0x1a9d
f_1a9d:
        anl     a,#0x0f
        add     a,#0x90
        da      a
        addc    a,#0x40
        da      a

        .org    0x1aa5
f_1aa5:
        mov     r7,a
        jnb     0x04,f_1ab4
        mov     a,r7
        add     a,#0xbf
        cjne    a,#0x1a,l_1aaf
l_1aaf:
        jnc     f_1ab4
        add     a,#0x61
        mov     r7,a

        .org    0x1ab4
f_1ab4:
        mov     a,0x09
        jz      l_1aba
        dec     0x09
l_1aba:
        inc     0x0c
        mov     a,0x0c
        jnz     l_1ac2
        inc     0x0b
l_1ac2:
        jnb     0x07,l_1ad3

        .org    0x1ac5
f_1ac5:
        mov     dptr,#0x071e
        clr     a
        mov     b,#0x01
        lcall   f_0faa
        mov     a,r7
        ljmp    f_0ce3
l_1ad3:
        ljmp    putchar
l_1ad6:
        mov     a,#0x03
        setb    0x07
        sjmp    l_1adf

; デバッグ用UARTへの書式付き出力(C51の標準ライブラリ)。
        .org    0x1adc
printf:
        clr     a
        clr     0x07
l_1adf:
        mov     0x08,a
        mov     dptr,#0x071e
        lcall   c51_pstxdata
        clr     a
        mov     0x09,a
        mov     0x0b,a
        mov     0x0c,a
l_1aee:
        mov     a,0x09
        jz      l_1af9
        mov     r7,#0x20
        lcall   f_1ab4
        sjmp    l_1aee
l_1af9:
        mov     0x0a,#0xff
        clr     0x01
        clr     0x00
        clr     0x02
        clr     0x03
        clr     0x05
        clr     0x06
        clr     0x08
        lcall   f_1a80
        mov     r7,a
        jnz     l_1b1d
        jnb     0x07,l_1b18
        mov     r7,#0x00
        lcall   f_1ac5
l_1b18:
        mov     r7,0x0c
        mov     r6,0x0b
        ret
l_1b1d:
        cjne    a,#0x25,l_1b7f
l_1b20:
        clr     psw.5
l_1b22:
        clr     0x04
        lcall   f_1a80
        mov     r7,a
        add     a,#0xd0
        cjne    a,#0x0a,l_1b2d
l_1b2d:
        jnc     l_1b49
        mov     b,#0x0a
        mov     r0,#0x09
        jnb     psw.5,l_1b3c
        inc     r0
        cjne    @r0,#0xff,l_1b3c
        inc     @r0
l_1b3c:
        xch     a,@r0
        mul     ab
        add     a,@r0
        mov     @r0,a
        jb      psw.5,l_1b47
        jnz     l_1b47
        setb    0x03
l_1b47:
        sjmp    l_1b22
l_1b49:
        add     a,#0xcf
        cjne    a,#0x1a,l_1b4e
l_1b4e:
        mov     a,r7
        jnc     l_1b55
        clr     acc.5
        setb    0x04
l_1b55:
        ljmp    l_1cc6
l_1b58:
        setb    0x01
        sjmp    l_1b22
l_1b5c:
        setb    0x00
        sjmp    l_1b20
l_1b60:
        setb    0x02
        sjmp    l_1b20
l_1b64:
        setb    psw.5
        sjmp    l_1b22
l_1b68:
        setb    0x05
        sjmp    l_1b20
l_1b6c:
        mov     r7,#0x20
        lcall   f_1ab4
l_1b71:
        jb      0x02,l_1b7b
        mov     a,#0x01
        cjne    a,0x09,l_1b79
l_1b79:
        jc      l_1b6c
l_1b7b:
        lcall   f_1a71
        mov     r7,a
l_1b7f:
        lcall   f_1ab4
l_1b82:
        ljmp    l_1aee
l_1b85:
        setb    0x08
l_1b87:
        setb    0x06
        sjmp    l_1b20
l_1b8b:
        lcall   f_1a71
        mov     r3,a
        lcall   f_1a71
        mov     r2,a
        lcall   f_1a71
        mov     r1,a
        orl     a,r2
        orl     a,r3
        jnz     l_1ba1
        mov     r1,#0x97
        mov     r2,#0x1d
        mov     r3,#0xff
l_1ba1:
        jb      0x02,l_1bd2
        mov     a,0x09
        jz      l_1bd2
        mov     r6,#0x00
l_1baa:
        mov     dpl,r6
        mov     dph,#0x00
        lcall   c51_cldoptr
        jz      l_1bba
        inc     r6
        mov     a,r6
        xrl     a,0x0a
        jnz     l_1baa
l_1bba:
        clr     psw.5
        mov     a,r3
        push    acc
        mov     a,r2
        push    acc
        mov     a,r1
        push    acc
        mov     a,r6
        lcall   f_1d0d
        pop     acc
        mov     r1,a
        pop     acc
        mov     r2,a
        pop     acc
        mov     r3,a
l_1bd2:
        lcall   c51_cldptr
        mov     r7,a
        jz      l_1b82
        mov     a,r3
        push    acc
        mov     a,r2
        push    acc
        mov     a,r1
        push    acc
        lcall   f_1ab4
        pop     acc
        add     a,#0x01
        mov     r1,a
        pop     acc
        addc    a,#0x00
        mov     r2,a
        pop     acc
        mov     r3,a
        mov     a,0x0a
        inc     a
        jz      l_1bd2
        djnz    0x0a,l_1bd2
        sjmp    l_1b82
l_1bfb:
        mov     r3,#0xff
        mov     r2,#>s_1d09
        mov     r1,#<s_1d09             ; "???"
        setb    0x02
        sjmp    l_1ba1
l_1c05:
        mov     r1,#0x10
        sjmp    l_1c0b
l_1c09:
        mov     r1,#0x08
l_1c0b:
        clr     0x06
        clr     0x08
        sjmp    l_1c19
l_1c11:
        setb    psw.5
        mov     r1,#0x0a
        sjmp    l_1c1b
l_1c17:
        mov     r1,#0x0a
l_1c19:
        clr     psw.5
l_1c1b:
        mov     a,0x0a
        inc     a
        jnz     l_1c22
        mov     0x0a,a
l_1c22:
        clr     a
        mov     r2,a
        mov     r5,a
        mov     r6,a
        mov     r7,a
        lcall   f_1a71
        mov     r4,a
        mov     r3,#0x08
        jb      0x01,l_1c43
        lcall   f_1a71
        mov     r5,a
        mov     r3,#0x10
        jnb     0x00,l_1c43
        lcall   f_1a71
        mov     r6,a
        lcall   f_1a71
        mov     r7,a
        mov     r3,#0x20
l_1c43:
        mov     a,r4
        rlc     a
        anl     c,psw.5
        mov     psw.5,c
        jnc     l_1c5e
        clr     c
        clr     a
        jnb     0x00,l_1c56
        subb    a,r7
        mov     r7,a
        clr     a
        subb    a,r6
        mov     r6,a
        clr     a
l_1c56:
        jb      0x01,l_1c5c
        subb    a,r5
        mov     r5,a
        clr     a
l_1c5c:
        subb    a,r4
        mov     r4,a
l_1c5e:
        clr     a
        xch     a,r3
        mov     r0,a
        clr     0x01
l_1c63:
        mov     a,r4
        jnz     l_1c72
        xch     a,r7
        xch     a,r6
        xch     a,r5
        xch     a,r4
        mov     a,r0
        add     a,#0xf8
        mov     r0,a
        jnz     l_1c63
        sjmp    l_1c89
l_1c72:
        clr     c
        mov     a,r7
        rlc     a
        mov     r7,a
        mov     a,r6
        rlc     a
        mov     r6,a
        mov     a,r5
        rlc     a
        mov     r5,a
        mov     a,r4
        rlc     a
        mov     r4,a
        mov     a,r3
        rlc     a
        mov     r3,a
        subb    a,r1
        jc      l_1c87
        mov     r3,a
        inc     r7
l_1c87:
        djnz    r0,l_1c72
l_1c89:
        mov     a,r3
        jnb     0x01,l_1c92
        mov     r0,a
        pop     acc
        swap    a
        orl     a,r0
l_1c92:
        cpl     0x01
        push    acc
        inc     r2
        mov     a,r4
        orl     a,r5
        orl     a,r6
        orl     a,r7
        mov     r0,#0x20
        mov     r3,#0x00
        jnz     l_1c63
        mov     a,r2
        cjne    a,0x0a,l_1ca5
l_1ca5:
        jc      l_1c63
        push    acc
        lcall   f_1d0f
        pop     b
l_1cae:
        pop     acc
        jb      0x01,l_1cb7
        swap    a
        push    acc
        swap    a
l_1cb7:
        cpl     0x01
        push    b
        lcall   f_1a9d
        pop     b
        djnz    b,l_1cae
        ljmp    l_1aee
l_1cc6:
        lcall   c51_ccase
        .db     >l_1b8b,<l_1b8b,0x53
        .db     >l_1c05,<l_1c05,0x58
        .db     >l_1b5c,<l_1b5c,0x4c
        .db     >l_1b58,<l_1b58,0x42
        .db     >l_1c09,<l_1c09,0x4f
        .db     >l_1c11,<l_1c11,0x44
        .db     >l_1c11,<l_1c11,0x49
        .db     >l_1b71,<l_1b71,0x43
        .db     >l_1c17,<l_1c17,0x55
        .db     >l_1bfb,<l_1bfb,0x46
        .db     >l_1bfb,<l_1bfb,0x45
        .db     >l_1bfb,<l_1bfb,0x47
        .db     >l_1db7,<l_1db7,0x50
        .db     >l_1b60,<l_1b60,0x2d
        .db     >l_1b64,<l_1b64,0x2e
        .db     >l_1b87,<l_1b87,0x2b
        .db     >l_1b68,<l_1b68,0x23
        .db     >l_1b85,<l_1b85,0x20
        .db     >l_1da0,<l_1da0,0x2a
        .db     >l_1b20,<l_1b20,0x48
        .db     0x00,0x00,>l_1b7f,<l_1b7f

        .org    0x1d09
s_1d09:
        .ascii  "???"
        .db     0x00

        .org    0x1d0d
f_1d0d:
        mov     r1,#0x0a

        .org    0x1d0f
f_1d0f:
        mov     c,psw.5
        jb      0x03,l_1d28
        jnb     0x05,l_1d20
        cjne    r1,#0x10,l_1d1c
        inc     a
        inc     a
l_1d1c:
        cjne    r1,#0x08,l_1d20
        inc     a
l_1d20:
        mov     c,psw.5
        jb      0x06,l_1d27
        jnc     l_1d28
l_1d27:
        inc     a
l_1d28:
        jb      0x02,l_1d93
        mov     0x02,c
        cjne    a,0x09,l_1d30
l_1d30:
        jnc     f_1d66
l_1d32:
        push    acc
        mov     r7,#0x20
        jnb     0x03,l_1d52
        mov     r7,#0x30
        mov     c,0x02
        orl     c,0x06
        orl     c,0x05
        jnc     l_1d52
        lcall   f_1d66
        clr     0x02
        clr     0x06
        clr     0x05
        clr     0x08
        mov     r7,#0x30
        sjmp    l_1d61
l_1d52:
        jnb     0x05,l_1d58
        mov     a,r1
        push    acc
l_1d58:
        lcall   f_1ab4
        jnb     0x05,l_1d61
        pop     acc
        mov     r1,a
l_1d61:
        pop     acc
        cjne    a,0x09,l_1d32

        .org    0x1d66
f_1d66:
        jnb     0x05,l_1d80
        mov     r7,#0x30
        cjne    r1,#0x10,l_1d7a
        lcall   f_1ab4
        mov     r7,#0x58
        jnb     0x04,l_1d7d
        mov     r7,#0x78
        sjmp    l_1d7d
l_1d7a:
        cjne    r1,#0x08,l_1d80
l_1d7d:
        lcall   f_1ab4
l_1d80:
        jnb     0x02,l_1d88
        mov     r7,#0x2d
l_1d85:
        ljmp    f_1ab4
l_1d88:
        mov     r7,#0x20
        jb      0x08,l_1d85
        mov     r7,#0x2b
        jb      0x06,l_1d85
        ret
l_1d93:
        mov     0x02,c
        sjmp    f_1d66

        .org    0x1d97
t_1d97:
        .ascii  "(null)"
        .db     0x00
l_1d9e:
        setb    0x01
l_1da0:
        lcall   f_1a71
        jnb     0x01,l_1d9e
        clr     0x01
        mov     r0,#0x09
        jnb     psw.5,l_1dae
        inc     r0
l_1dae:
        mov     @r0,a
        ljmp    l_1b20

        .org    0x1db2
t_1db2:
        .db     0x2d,0x50,0x43,0x49,0x58
l_1db7:
        lcall   f_1a71
        add     a,#0x03
        cjne    a,#0x05,l_1dbf
l_1dbf:
        jc      l_1dc2
        clr     a
l_1dc2:
        mov     dptr,#t_1db2
        movc    a,@a+dptr
        lcall   f_1aa5
        mov     a,#0x3a
        lcall   f_1aa5
        setb    0x03
        mov     0x09,#0x04
        ljmp    l_1c05

        .org    0x1dd6
f_1dd6:
        mov     dptr,#0x0b84

        .org    0x1dd9
f_1dd9:
        movx    a,@dptr
        mov     r7,a
        mov     r5,#0x01

; 出力を開始する。
        .org    0x1ddd
tx_start:
        mov     dptr,#0x04f6
        mov     a,r7
        movx    @dptr,a
        clr     a
        inc     dptr
        movx    @dptr,a
        mov     a,r5
        cjne    a,#0x01,l_1e24
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r3,a
        add     a,acc
        add     a,acc
        add     a,#<0x0b7a
        mov     dpl,a
        clr     a
        addc    a,#>0x0b7a
        mov     dph,a
        lcall   c51_lstkxdata
        .db     0x00,0x00,0x00,0x00
        mov     a,#0x82
        add     a,r3
        mov     dpl,a
        clr     a
        addc    a,#0x0b
        mov     dph,a
        clr     a
        movx    @dptr,a
        mov     dptr,#0x04f6
        movx    a,@dptr
        add     a,acc
        add     a,#<0x0b76
        mov     dpl,a
        clr     a
        addc    a,#>0x0b76
        mov     dph,a
        clr     a
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        ljmp    l_20f0
l_1e24:
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     b,#0x04
        mul     ab
        add     a,#0x7a
        mov     r1,a
        mov     a,#0x0b
        addc    a,b
        mov     r2,a
        mov     r3,#0x01
        movx    a,@dptr
        add     a,acc
        add     a,#<0x0b76
        mov     dpl,a
        clr     a
        addc    a,#>0x0b76
        mov     dph,a
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        lcall   elapsed
        mov     a,r7
        jnz     l_1e50
        ljmp    l_20f0
l_1e50:
        mov     dptr,#tick
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r3,a
        add     a,acc
        add     a,acc
        add     a,#<0x0b7a
        mov     dpl,a
        clr     a
        addc    a,#>0x0b7a
        mov     dph,a
        lcall   c51_lstxdata
        mov     a,#0x82
        add     a,r3
        mov     dpl,a
        clr     a
        addc    a,#0x0b
        mov     dph,a
        movx    a,@dptr
        cjne    a,#0x07,l_1e81
l_1e81:
        jc      l_1e86
        ljmp    l_20d2
l_1e86:
        mov     dptr,#jt_1e8d
        mov     r0,a
        add     a,r0
        add     a,r0
        jmp     @a+dptr
jt_1e8d:
        ljmp    l_1ea2
        ljmp    l_1ed8
        ljmp    l_1ef5
        ljmp    l_1f48
        ljmp    l_1ff3
        ljmp    l_2046
        ljmp    l_2079
l_1ea2:
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        add     a,#<0x0b74
        mov     dpl,a
        clr     a
        addc    a,#>0x0b74
        mov     dph,a
        clr     a
        movx    @dptr,a
        mov     r5,a
        lcall   f_afad
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r5,a
        clr     a
        mov     r7,a
        lcall   f_dec3
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        add     a,#<0x0b74
        mov     dpl,a
        clr     a
        addc    a,#>0x0b74
        mov     dph,a
        movx    a,@dptr
        mov     r3,a
        clr     a
        mov     r5,a
        lcall   f_a7da
        ljmp    l_2065
l_1ed8:
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        clr     a
        mov     r5,a
        lcall   f_afad
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        lcall   f_d95d
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        lcall   f_d270
        ljmp    l_2065
l_1ef5:
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        lcall   f_d137
        mov     a,r7
        jz      l_1f21
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        add     a,#<0x0b82
        mov     dpl,a
        clr     a
        addc    a,#>0x0b82
        mov     dph,a
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        mov     r3,#0xff
        mov     r2,#>s_27dc
        mov     r1,#<s_27dc             ; "TX%bxPLL Done"
        mov     dptr,#0x0721
        mov     a,r7
        movx    @dptr,a
        lcall   printf
        sjmp    l_1f41
l_1f21:
        mov     r3,#0xff
        mov     r2,#>s_27ec
        mov     r1,#<s_27ec             ; "Tx%bx Cal Fail"
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     dptr,#0x0524
        movx    @dptr,a
        lcall   printf_verbose
        mov     dptr,#0x04f6
        movx    a,@dptr
        add     a,#<0x0b82
        mov     dpl,a
        clr     a
        addc    a,#>0x0b82
        mov     dph,a
        clr     a
        movx    @dptr,a
l_1f41:
        mov     dptr,#0x04f6
        movx    a,@dptr
        ljmp    l_20c1
l_1f48:
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        lcall   f_def8
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        clr     a
        mov     r5,a
        lcall   f_835b
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        mov     r5,#0x01
        lcall   f_d537
        lcall   f_adaf
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        lcall   tx_print_freq
        mov     r6,ar7
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        add     a,#<0x0b74
        mov     dpl,a
        clr     a
        addc    a,#>0x0b74
        mov     dph,a
        mov     a,r6
        movx    @dptr,a
        mov     a,#0x74
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#0x0b
        mov     dph,a
        movx    a,@dptr
        mov     r5,a
        lcall   f_875a
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        mov     r5,#0x01
        lcall   f_d632
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        clr     a
        mov     r5,a
        lcall   f_d4ed
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        clr     a
        mov     r5,a
        lcall   f_d512
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        mov     r5,#0x01
        lcall   f_d512
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        mov     r5,#0x01
        lcall   f_d4ed
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        clr     a
        mov     r5,a
        lcall   f_930f
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        add     a,#<0x0b82
        mov     dpl,a
        clr     a
        addc    a,#>0x0b82
        mov     dph,a
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        mov     a,r7
        add     a,acc
        add     a,#<0x0b76
        mov     dpl,a
        clr     a
        addc    a,#>0x0b76
        mov     dph,a
        mov     a,#0x01
        movx    @dptr,a
        inc     dptr
        mov     a,#0x18
        movx    @dptr,a
        ljmp    l_20f0
l_1ff3:
        lcall   f_adaf
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        add     a,#<0x0b74
        mov     dpl,a
        clr     a
        addc    a,#>0x0b74
        mov     dph,a
        movx    a,@dptr
        mov     r3,a
        mov     r5,#0x03
        lcall   f_a7da
        lcall   f_adaf
        mov     r3,#0xff
        mov     r2,#>s_27fd
        mov     r1,#<s_27fd             ; "TX%bx ON"
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     dptr,#0x0721
        movx    @dptr,a
        lcall   printf
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        add     a,acc
        add     a,#<0x0b76
        mov     dpl,a
        clr     a
        addc    a,#>0x0b76
        mov     dph,a
        mov     a,#0x03
        movx    @dptr,a
        inc     dptr
        mov     a,#0x20
        movx    @dptr,a
        mov     a,#0x82
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#0x0b
        mov     dph,a
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        ljmp    l_20f0
l_2046:
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        mov     r5,#0x01
        lcall   f_d31c
        lcall   f_adaf
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        clr     a
        mov     r5,a
        lcall   f_d537
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        lcall   tx_print_timing
l_2065:
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        add     a,#<0x0b82
        mov     dpl,a
        clr     a
        addc    a,#>0x0b82
        mov     dph,a
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        mov     a,r7
        sjmp    l_20c1
l_2079:
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        clr     a
        mov     r5,a
        lcall   f_d78c
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        mov     r5,#0x01
        lcall   f_3d9b
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        mov     r5,#0x01
        lcall   tx_watch
        mov     r5,#0x01
        clr     a
        mov     r7,a
        lcall   f_d07d
        mov     r5,#0x01
        mov     r7,#0x01
        lcall   f_d07d
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        mov     r5,#0x01
        lcall   rx_error_count
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        add     a,#<0x0b82
        mov     dpl,a
        clr     a
        addc    a,#>0x0b82
        mov     dph,a
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        mov     a,r7
l_20c1:
        add     a,acc
        add     a,#<0x0b76
        mov     dpl,a
        clr     a
        addc    a,#>0x0b76
        mov     dph,a
        clr     a
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        sjmp    l_20f0
l_20d2:
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        mov     r5,#0x02
        lcall   rx_error_count
        mov     dptr,#0x04f6
        movx    a,@dptr
        add     a,#<0x0b82
        mov     dpl,a
        clr     a
        addc    a,#>0x0b82
        mov     dph,a
        clr     a
        movx    @dptr,a
        mov     dptr,#0x04f7
        inc     a
        movx    @dptr,a
l_20f0:
        mov     dptr,#0x04f7
        movx    a,@dptr
        mov     r7,a
        ret

        .org    0x20f6
f_20f6:
        mov     dptr,#0x053f
        mov     a,r3
        movx    @dptr,a
        inc     dptr
        mov     a,r2
        movx    @dptr,a
        inc     dptr
        mov     a,r1
        movx    @dptr,a
        mov     a,r7
        cjne    a,#0x0e,l_2105
l_2105:
        jc      l_210a
        ljmp    l_2407
l_210a:
        mov     dptr,#jt_2111
        mov     r0,a
        add     a,r0
        add     a,r0
        jmp     @a+dptr
jt_2111:
        ljmp    l_213b
        ljmp    l_2157
        ljmp    l_2195
        ljmp    l_21c4
        ljmp    l_2202
        ljmp    l_2231
        ljmp    l_2268
        ljmp    l_22a5
        ljmp    l_22e5
        ljmp    l_2327
        ljmp    l_2367
        ljmp    l_23a4
        ljmp    l_23c4
        ljmp    l_23e4
l_213b:
        mov     dptr,#0x053f
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x0001
        lcall   c51_cldoptr
        mov     r6,a
        lcall   c51_cldptr
        mov     r4,#0x00
        add     a,#0x00
        ljmp    l_2322
l_2157:
        mov     dptr,#0x053f
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x0004
        lcall   c51_cldoptr
        anl     a,#0xf0
        mov     r7,a
        mov     dptr,#0x0545
        clr     a
        movx    @dptr,a
        inc     dptr
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0x0002
        lcall   c51_cldoptr
        mov     r5,a
        mov     r4,#0x00
        mov     dptr,#0x0546
        movx    a,@dptr
        swap    a
        mov     r0,a
        anl     a,#0x0f
        xch     a,r0
        xrl     a,r0
        mov     r7,a
        mov     dptr,#0x0545
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        orl     a,r0
        mov     r6,a
        mov     a,r7
        add     a,r5
        ljmp    l_2322
l_2195:
        mov     dptr,#0x053f
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x0004
        lcall   c51_cldoptr
        anl     a,#0x0f
        mov     r7,a
        mov     dptr,#0x0545
        clr     a
        movx    @dptr,a
        inc     dptr
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0x0003
        lcall   c51_cldoptr
        mov     r5,a
        mov     r4,#0x00
        mov     dptr,#0x0546
        movx    a,@dptr
        mov     r6,a
        clr     a
        add     a,r5
        ljmp    l_2322
l_21c4:
        mov     dptr,#0x053f
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x0007
        lcall   c51_cldoptr
        anl     a,#0xf0
        mov     r7,a
        mov     dptr,#0x0545
        clr     a
        movx    @dptr,a
        inc     dptr
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0x0005
        lcall   c51_cldoptr
        mov     r5,a
        mov     r4,#0x00
        mov     dptr,#0x0546
        movx    a,@dptr
        swap    a
        mov     r0,a
        anl     a,#0x0f
        xch     a,r0
        xrl     a,r0
        mov     r7,a
        mov     dptr,#0x0545
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        orl     a,r0
        mov     r6,a
        mov     a,r7
        add     a,r5
        ljmp    l_2322
l_2202:
        mov     dptr,#0x053f
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x0007
        lcall   c51_cldoptr
        anl     a,#0x0f
        mov     r7,a
        mov     dptr,#0x0545
        clr     a
        movx    @dptr,a
        inc     dptr
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0x0006
        lcall   c51_cldoptr
        mov     r5,a
        mov     r4,#0x00
        mov     dptr,#0x0546
        movx    a,@dptr
        mov     r6,a
        clr     a
        add     a,r5
        ljmp    l_2322
l_2231:
        mov     dptr,#0x053f
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x000b
        lcall   c51_cldoptr
        anl     a,#0xc0
        mov     r7,a
        mov     dptr,#0x0545
        clr     a
        movx    @dptr,a
        inc     dptr
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0x0008
        lcall   c51_cldoptr
        mov     r5,a
        mov     r4,#0x00
        mov     dptr,#0x0545
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r0,#0x02
l_225f:
        clr     c
        rlc     a
        xch     a,r6
        rlc     a
        xch     a,r6
        djnz    r0,l_225f
        sjmp    l_22de
l_2268:
        mov     dptr,#0x053f
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x000b
        lcall   c51_cldoptr
        anl     a,#0x30
        mov     r7,a
        mov     dptr,#0x0545
        clr     a
        movx    @dptr,a
        inc     dptr
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0x0009
        lcall   c51_cldoptr
        mov     r5,a
        mov     r4,#0x00
        mov     dptr,#0x0546
        movx    a,@dptr
        swap    a
        mov     r0,a
        anl     a,#0x0f
        xch     a,r0
        xrl     a,r0
        mov     r7,a
        mov     dptr,#0x0545
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        orl     a,r0
        mov     r6,a
        mov     a,r7
        add     a,r5
        sjmp    l_2322
l_22a5:
        mov     dptr,#0x053f
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x000b
        lcall   c51_cldoptr
        anl     a,#0x0c
        mov     r7,a
        mov     dptr,#0x0545
        clr     a
        movx    @dptr,a
        inc     dptr
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0x000a
        lcall   c51_cldoptr
        mov     r7,a
        swap    a
        anl     a,#0x0f
        mov     r5,a
        mov     r4,#0x00
        mov     dptr,#0x0545
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r0,#0x02
l_22d7:
        clr     c
        rlc     a
        xch     a,r6
        rlc     a
        xch     a,r6
        djnz    r0,l_22d7
l_22de:
        add     a,r5
        mov     r7,a
        mov     a,r6
        addc    a,r4
        ljmp    l_2396
l_22e5:
        mov     dptr,#0x053f
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x000b
        lcall   c51_cldoptr
        anl     a,#0x03
        mov     r7,a
        mov     dptr,#0x0545
        clr     a
        movx    @dptr,a
        inc     dptr
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0x000a
        lcall   c51_cldoptr
        anl     a,#0x0f
        mov     r5,a
        mov     r4,#0x00
        mov     dptr,#0x0546
        movx    a,@dptr
        swap    a
        mov     r0,a
        anl     a,#0x0f
        xch     a,r0
        xrl     a,r0
        mov     r7,a
        mov     dptr,#0x0545
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        orl     a,r0
        mov     r6,a
        mov     a,r7
        add     a,r5
l_2322:
        mov     r7,a
        mov     a,r4
        addc    a,r6
        sjmp    l_2396
l_2327:
        mov     dptr,#0x053f
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x000e
        lcall   c51_cldoptr
        anl     a,#0xf0
        mov     r7,a
        mov     dptr,#0x0545
        clr     a
        movx    @dptr,a
        inc     dptr
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0x000c
        lcall   c51_cldoptr
        mov     r5,a
        mov     r4,#0x00
        mov     dptr,#0x0546
        movx    a,@dptr
        swap    a
        mov     r0,a
        anl     a,#0x0f
        xch     a,r0
        xrl     a,r0
        mov     r7,a
        mov     dptr,#0x0545
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        orl     a,r0
        mov     r6,a
        mov     a,r7
        add     a,r5
        mov     r7,a
        mov     a,r4
        addc    a,r6
        sjmp    l_2396
l_2367:
        mov     dptr,#0x053f
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x000e
        lcall   c51_cldoptr
        anl     a,#0x0f
        mov     r7,a
        mov     dptr,#0x0545
        clr     a
        movx    @dptr,a
        inc     dptr
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0x000d
        lcall   c51_cldoptr
        mov     r5,a
        mov     r4,#0x00
        mov     dptr,#0x0546
        movx    a,@dptr
        mov     r6,a
        clr     a
        add     a,r5
        mov     r7,a
        mov     a,r4
        addc    a,r6
l_2396:
        mov     r1,a
        mov     dptr,#0x0542
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        xch     a,r1
        sjmp    l_2402
l_23a4:
        mov     dptr,#0x053f
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x000f
        lcall   c51_cldoptr
        mov     r7,a
        mov     dptr,#0x0542
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        clr     a
        sjmp    l_2402
l_23c4:
        mov     dptr,#0x053f
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x0010
        lcall   c51_cldoptr
        mov     r7,a
        mov     dptr,#0x0542
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        clr     a
        sjmp    l_2402
l_23e4:
        mov     dptr,#0x053f
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x0011
        lcall   c51_cldoptr
        mov     r7,a
        mov     dptr,#0x0542
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        clr     a
l_2402:
        mov     b,r7
        lcall   f_0d94
l_2407:
        ret

        .org    0x2408
f_2408:
        mov     dptr,#0x0510
        mov     a,r5
        movx    @dptr,a
        inc     dptr
        mov     a,r2
        movx    @dptr,a
        inc     dptr
        mov     a,r3
        movx    @dptr,a
        mov     r6,#0x00
        mov     r3,#0x03
        mov     r2,#0x00
        clr     a
        mov     r5,a
        mov     r4,a
        lcall   f_aeaf
        mov     a,r7
        mov     b,#0x12
        mul     ab
        add     a,#0xe0
        mov     r1,a
        mov     a,#0x08
        addc    a,b
        mov     r2,a
        mov     dptr,#0x0515
        mov     a,#0x01
        movx    @dptr,a
        inc     dptr
        mov     a,r2
        movx    @dptr,a
        inc     dptr
        mov     a,r1
        movx    @dptr,a
        mov     dptr,#0x0510
        movx    a,@dptr
        cjne    a,#0x09,l_243f
l_243f:
        jc      l_2444
        ljmp    l_2717
l_2444:
        mov     dptr,#jt_244b
        mov     r0,a
        add     a,r0
        add     a,r0
        jmp     @a+dptr
jt_244b:
        ljmp    l_2466
        ljmp    l_2492
        ljmp    l_24cf
        ljmp    l_250c
        ljmp    l_2554
        ljmp    l_2591
        ljmp    l_25dd
        ljmp    l_2625
        ljmp    l_269d
l_2466:
        mov     dptr,#0x0511
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0515
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     a,r7
        lcall   f_0ce3
        mov     dptr,#0x0511
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0515
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x0001
        mov     a,r7
        ljmp    c51_cstoptr
l_2492:
        mov     dptr,#0x0514
        mov     a,#0x0f
        movx    @dptr,a
        mov     dptr,#0x0511
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        mov     r7,a
        mov     dptr,#0x0515
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x0002
        mov     a,r7
        lcall   c51_cstoptr
        mov     dptr,#0x0004
        lcall   c51_cldoptr
        anl     a,#0x0f
        mov     dptr,#0x0513
        movx    @dptr,a
        mov     a,r4
        swap    a
        mov     r0,a
        anl     a,#0xf0
        xch     a,r0
        mov     a,r5
        swap    a
        anl     a,#0x0f
        orl     a,r0
        mov     r7,a
        mov     a,#0x0f
        sjmp    l_24ff
l_24cf:
        mov     dptr,#0x0514
        mov     a,#0xf0
        movx    @dptr,a
        mov     dptr,#0x0511
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0515
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x0003
        mov     a,r7
        lcall   c51_cstoptr
        mov     dptr,#0x0004
        lcall   c51_cldoptr
        anl     a,#0xf0
        mov     dptr,#0x0513
        movx    @dptr,a
        mov     a,r4
        mov     r7,a
        mov     a,#0xf0
l_24ff:
        cpl     a
        anl     a,r7
        mov     r7,a
        movx    a,@dptr
        orl     a,r7
        mov     r7,a
        movx    @dptr,a
        mov     a,r1
        add     a,#0x04
        ljmp    l_270c
l_250c:
        mov     dptr,#0x0514
        mov     a,#0x0f
        movx    @dptr,a
        mov     dptr,#0x0511
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        mov     r7,a
        mov     dptr,#0x0515
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x0005
        mov     a,r7
        lcall   c51_cstoptr
        mov     dptr,#0x0007
        lcall   c51_cldoptr
        anl     a,#0x0f
        mov     dptr,#0x0513
        movx    @dptr,a
        mov     a,r4
        swap    a
        mov     r0,a
        anl     a,#0xf0
        xch     a,r0
        mov     a,r5
        swap    a
        anl     a,#0x0f
        orl     a,r0
        mov     r7,a
        mov     a,#0x0f
        cpl     a
        anl     a,r7
        mov     r7,a
        movx    a,@dptr
        orl     a,r7
        mov     r7,a
        movx    @dptr,a
        mov     a,r1
        add     a,#0x07
        ljmp    l_270c
l_2554:
        mov     dptr,#0x0514
        mov     a,#0xf0
        movx    @dptr,a
        mov     dptr,#0x0511
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0515
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x0006
        mov     a,r7
        lcall   c51_cstoptr
        mov     dptr,#0x0007
        lcall   c51_cldoptr
        anl     a,#0xf0
        mov     dptr,#0x0513
        movx    @dptr,a
        mov     a,r4
        mov     r7,a
        mov     a,#0xf0
        cpl     a
        anl     a,r7
        mov     r7,a
        movx    a,@dptr
        orl     a,r7
        mov     r7,a
        movx    @dptr,a
        mov     a,r1
        add     a,#0x07
        ljmp    l_270c
l_2591:
        mov     dptr,#0x0514
        mov     a,#0x3f
        movx    @dptr,a
        mov     dptr,#0x0511
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        mov     r7,a
        mov     dptr,#0x0515
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x0008
        mov     a,r7
        lcall   c51_cstoptr
        mov     dptr,#0x000b
        lcall   c51_cldoptr
        anl     a,#0x3f
        mov     dptr,#0x0513
        movx    @dptr,a
        mov     a,r5
        mov     r6,ar4
        mov     r0,#0x02
l_25c3:
        xch     a,r6
        clr     c
        rrc     a
        xch     a,r6
        rrc     a
        djnz    r0,l_25c3
        mov     r7,a
        mov     a,#0x3f
        cpl     a
        anl     a,r7
        mov     r7,a
        mov     dptr,#0x0513
        movx    a,@dptr
        orl     a,r7
        mov     r7,a
        movx    @dptr,a
        mov     a,r1
        add     a,#0x0b
        ljmp    l_270c
l_25dd:
        mov     dptr,#0x0514
        mov     a,#0xcf
        movx    @dptr,a
        mov     dptr,#0x0511
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        mov     r7,a
        mov     dptr,#0x0515
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x0009
        mov     a,r7
        lcall   c51_cstoptr
        mov     dptr,#0x000b
        lcall   c51_cldoptr
        anl     a,#0xcf
        mov     dptr,#0x0513
        movx    @dptr,a
        mov     a,r4
        swap    a
        mov     r0,a
        anl     a,#0xf0
        xch     a,r0
        mov     a,r5
        swap    a
        anl     a,#0x0f
        orl     a,r0
        mov     r7,a
        mov     a,#0xcf
        cpl     a
        anl     a,r7
        mov     r7,a
        movx    a,@dptr
        orl     a,r7
        mov     r7,a
        movx    @dptr,a
        mov     a,r1
        add     a,#0x0b
        ljmp    l_270c
l_2625:
        mov     dptr,#0x0514
        mov     a,#0x0f
        movx    @dptr,a
        inc     dptr
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x000a
        lcall   c51_cldoptr
        anl     a,#0x0f
        mov     r7,a
        mov     dptr,#0x0513
        movx    @dptr,a
        mov     dptr,#0x0511
        inc     dptr
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r6,a
        mov     a,#0x0f
        cpl     a
        anl     a,r6
        orl     a,r7
        mov     r7,a
        inc     dptr
        movx    @dptr,a
        mov     a,r1
        add     a,#0x0a
        mov     r1,a
        clr     a
        addc    a,r2
        mov     r2,a
        lcall   c51_cldptr
        orl     a,r7
        lcall   f_0ce3
        mov     dptr,#0x0514
        mov     a,#0xf3
        movx    @dptr,a
        inc     dptr
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x000b
        lcall   c51_cldoptr
        anl     a,#0xf3
        mov     r7,a
        mov     dptr,#0x0513
        movx    @dptr,a
        mov     r5,a
        mov     dptr,#0x0511
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r0,#0x02
l_2686:
        xch     a,r6
        clr     c
        rrc     a
        xch     a,r6
        rrc     a
        djnz    r0,l_2686
        mov     r7,a
        mov     a,#0xf3
        cpl     a
        anl     a,r7
        orl     a,r5
        mov     r7,a
        mov     dptr,#0x0513
        movx    @dptr,a
        mov     a,r1
        add     a,#0x0b
        sjmp    l_270c
l_269d:
        mov     dptr,#0x0514
        mov     a,#0xf0
        movx    @dptr,a
        inc     dptr
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x000a
        lcall   c51_cldoptr
        anl     a,#0xf0
        mov     r7,a
        mov     dptr,#0x0513
        movx    @dptr,a
        mov     dptr,#0x0511
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        mov     a,#0xf0
        cpl     a
        anl     a,r6
        orl     a,r7
        mov     r7,a
        inc     dptr
        movx    @dptr,a
        mov     a,r1
        add     a,#0x0a
        mov     r1,a
        clr     a
        addc    a,r2
        mov     r2,a
        lcall   c51_cldptr
        orl     a,r7
        lcall   f_0ce3
        mov     dptr,#0x0514
        mov     a,#0xfc
        movx    @dptr,a
        inc     dptr
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x000b
        lcall   c51_cldoptr
        anl     a,#0xfc
        mov     dptr,#0x0513
        movx    @dptr,a
        mov     r5,a
        mov     dptr,#0x0511
        movx    a,@dptr
        swap    a
        mov     r0,a
        anl     a,#0xf0
        xch     a,r0
        inc     dptr
        movx    a,@dptr
        swap    a
        anl     a,#0x0f
        orl     a,r0
        mov     r7,a
        mov     a,#0xfc
        cpl     a
        anl     a,r7
        orl     a,r5
        mov     r7,a
        inc     dptr
        movx    @dptr,a
        mov     a,r1
        add     a,#0x0b
l_270c:
        mov     r1,a
        clr     a
        addc    a,r2
        mov     r2,a
        lcall   c51_cldptr
        orl     a,r7
        lcall   f_0ce3
l_2717:
        ret

        .org    0x2718
s_2718:
        .db     0x0d,0x0a
        .ascii  "TX%bx:hs=%ld hbp=%ld hfp=%ld htotal=%ld hact=%ld"
        .db     0x00
s_274b:
        .db     0x0d,0x0a
        .ascii  "TX%bx:vs=%ld vbp=%ld vfp=%ld vtotal=%ld vact=%ld"
        .db     0x00
s_277e:
        .db     0x0d,0x0a
        .ascii  "TX%bxHpdRsen ALL High"
        .db     0x00
s_2796:
        .db     0x0d,0x0a
        .ascii  "TX%bxHpdRsen ALL Low"
        .db     0x00
s_27ad:
        .db     0x0d,0x0a
        .ascii  "TX%bxHpd=Low"
        .db     0x00
s_27bc:
        .db     0x0d,0x0a
        .ascii  "TX%bxRsen=Low"
        .db     0x00
s_27cc:
        .db     0x0d,0x0a
        .ascii  "TX%bxEdidchg1"
        .db     0x00
s_27dc:
        .db     0x0d,0x0a
        .ascii  "TX%bxPLL Done"
        .db     0x00
s_27ec:
        .db     0x0d,0x0a
        .ascii  "Tx%bx Cal Fail"
        .db     0x00
s_27fd:
        .db     0x0d,0x0a
        .ascii  "TX%bx ON"
        .db     0x00
s_2808:
        .db     0x0d,0x0a
        .ascii  "TX%bx Fre=%ld"
        .db     0x00
s_2818:
        .db     0x0d,0x0a
        .ascii  "RX%bx avmute set"
        .db     0x00
s_282b:
        .db     0x0d,0x0a
        .ascii  "RX%bx avmute clr"
        .db     0x00
s_283e:
        .db     0x0d,0x0a
        .ascii  "TX%bxStage=HL"
        .db     0x00
s_284e:
        .db     0x0d,0x0a
        .ascii  "TX%bxEdidChg0"
        .db     0x00
s_285e:
        .db     0x0d,0x0a
        .ascii  "TX%bxStage=LH"
        .db     0x00
t_286e:
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00

; 出力0のモニターから、DDCでEDIDを読む。
        .org    0x29ee
edid_read_tx0:
        mov     dptr,#0x068c
        mov     a,r3
        movx    @dptr,a
        inc     dptr
        mov     a,r2
        movx    @dptr,a
        inc     dptr
        mov     a,r1
        movx    @dptr,a
        clr     a
        inc     dptr
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        mov     r0,#0x99
        mov     r4,#0x06
        mov     r5,#0x01
        mov     r3,#0xff
        mov     r2,#>t_51da
        mov     r1,#<t_51da
        mov     r6,a
        mov     r7,#0x80
        lcall   c51_copy
        clr     a
        mov     dptr,#0x0719
        movx    @dptr,a
        mov     dptr,#0xeb06
        movx    a,@dptr
        anl     a,#0xf7
        movx    @dptr,a
        mov     dptr,#0xeb9f
        movx    a,@dptr
        anl     a,#0xbf
        movx    @dptr,a
        mov     dptr,#0xeb78
        movx    a,@dptr
        orl     a,#0x10
        movx    @dptr,a
        mov     dptr,#0xeb09
        movx    a,@dptr
        anl     a,#0x7f
        movx    @dptr,a
        mov     dptr,#0xebd6
        movx    a,@dptr
        anl     a,#0xfe
        movx    @dptr,a
        mov     dptr,#0xeb04
        mov     a,#0xa0
        movx    @dptr,a
        clr     a
        mov     dptr,#0x0695
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
l_2a55:
        mov     dptr,#0x0695
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        clr     c
        subb    a,#0x08
        mov     a,r6
        subb    a,#0x00
        jc      l_2a68
        ljmp    l_2b24
l_2a68:
        mov     a,r7
        swap    a
        rlc     a
        anl     a,#0xe0
        mov     dptr,#0xeb9d
        movx    @dptr,a
        mov     dptr,#0xeb9e
        mov     a,#0x20
        movx    @dptr,a
        mov     dptr,#0xeb9f
        mov     a,#0x84
        movx    @dptr,a
        mov     r7,#0x0a
        mov     r6,#0x00
        lcall   delay_us
        mov     dptr,#0xeb9f
        mov     a,#0x9c
        movx    @dptr,a
        clr     a
        mov     dptr,#0x0697
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
l_2a91:
        mov     dptr,#0xeb30
        movx    a,@dptr
        jb      acc.0,l_2abc
        mov     r7,#0x64
        mov     r6,#0x00
        lcall   delay_us
        mov     dptr,#0x0698
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        jnz     l_2aad
        mov     dptr,#0x0697
        movx    a,@dptr
        inc     a
        movx    @dptr,a
l_2aad:
        clr     c
        mov     dptr,#0x0698
        movx    a,@dptr
        subb    a,#0x96
        mov     dptr,#0x0697
        movx    a,@dptr
        subb    a,#0x00
        jc      l_2a91
l_2abc:
        clr     a
        mov     dptr,#0x068f
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
l_2ac3:
        mov     dptr,#0x068f
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        clr     c
        subb    a,#0x20
        mov     a,r4
        subb    a,#0x00
        jnc     l_2b13
        mov     dptr,#0xebe0
        movx    a,@dptr
        mov     r7,a
        push    ar7
        mov     dptr,#0x0695
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r0,#0x05
l_2ae3:
        clr     c
        rlc     a
        xch     a,r6
        rlc     a
        xch     a,r6
        djnz    r0,l_2ae3
        add     a,r5
        mov     r7,a
        mov     a,r4
        addc    a,r6
        mov     r6,a
        mov     dptr,#0x068c
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dpl,r7
        mov     dph,r6
        pop     acc
        lcall   c51_cstoptr
        mov     dptr,#0x0690
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        jnz     l_2ac3
        mov     dptr,#0x068f
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        sjmp    l_2ac3
l_2b13:
        mov     dptr,#0x0696
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        jnz     l_2b21
        mov     dptr,#0x0695
        movx    a,@dptr
        inc     a
        movx    @dptr,a
l_2b21:
        ljmp    l_2a55
l_2b24:
        mov     dptr,#0x068c
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x007e
        lcall   c51_cldoptr
        mov     r7,a
        mov     dptr,#0x04c0
        movx    @dptr,a
        cjne    r7,#0x01,l_2b45
        lcall   f_9ac9
        mov     dptr,#0x04c0
        mov     a,r7
        movx    @dptr,a
l_2b45:
        mov     dptr,#0x04c0
        movx    a,@dptr
        mov     r7,a
        setb    c
        subb    a,#0x01
        jnc     l_2b52
        ljmp    l_2cc2
l_2b52:
        mov     a,r7
        subb    a,#0x08
        jc      l_2b5a
        ljmp    l_2cc2
l_2b5a:
        mov     dptr,#0xeb0d
        mov     a,#0xa0
        movx    @dptr,a
        mov     dptr,#0xeb04
        movx    @dptr,a
        clr     a
        mov     dptr,#0x0695
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
l_2b6b:
        mov     dptr,#0x04c0
        movx    a,@dptr
        add     a,#0xff
        mov     r7,a
        clr     a
        addc    a,#0xff
        mov     r6,a
        mov     a,r7
        mov     r0,#0x02
l_2b79:
        clr     c
        rlc     a
        xch     a,r6
        rlc     a
        xch     a,r6
        djnz    r0,l_2b79
        mov     r7,a
        mov     dptr,#0x0695
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        clr     c
        subb    a,r7
        mov     a,r4
        subb    a,r6
        jc      l_2b92
        ljmp    l_2cc2
l_2b92:
        mov     dptr,#0xeb0d
        movx    a,@dptr
        anl     a,#0xf0
        mov     r7,a
        movx    @dptr,a
        mov     r3,a
        mov     a,r5
        mov     r6,ar4
        mov     r0,#0x03
l_2ba0:
        xch     a,r6
        clr     c
        rrc     a
        xch     a,r6
        rrc     a
        djnz    r0,l_2ba0
        inc     a
        orl     a,r3
        mov     dptr,#0xeb0d
        movx    @dptr,a
        mov     a,r5
        swap    a
        rlc     a
        anl     a,#0xe0
        mov     dptr,#0xeb9d
        movx    @dptr,a
        mov     dptr,#0xeb9e
        mov     a,#0x20
        movx    @dptr,a
        mov     dptr,#0xeb9f
        mov     a,#0x90
        movx    @dptr,a
        mov     r7,#0x0a
        mov     r6,#0x00
        lcall   delay_us
        mov     dptr,#0xeb9f
        mov     a,#0x9c
        movx    @dptr,a
        clr     a
        mov     dptr,#0x0697
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
l_2bd6:
        mov     dptr,#0xeb30
        movx    a,@dptr
        jb      acc.0,l_2c01
        mov     r7,#0x64
        mov     r6,#0x00
        lcall   delay_us
        mov     dptr,#0x0698
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        jnz     l_2bf2
        mov     dptr,#0x0697
        movx    a,@dptr
        inc     a
        movx    @dptr,a
l_2bf2:
        clr     c
        mov     dptr,#0x0698
        movx    a,@dptr
        subb    a,#0x96
        mov     dptr,#0x0697
        movx    a,@dptr
        subb    a,#0x00
        jc      l_2bd6
l_2c01:
        clr     a
        mov     dptr,#0x068f
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
l_2c08:
        mov     dptr,#0x068f
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        clr     c
        subb    a,#0x20
        mov     a,r4
        subb    a,#0x00
        jnc     l_2c4f
        mov     dptr,#0xebe0
        movx    a,@dptr
        mov     r3,a
        mov     r6,#0x00
        mov     dptr,#0x0696
        movx    a,@dptr
        anl     a,#0x03
        mov     r0,#0x05
l_2c27:
        clr     c
        rlc     a
        xch     a,r6
        rlc     a
        xch     a,r6
        djnz    r0,l_2c27
        add     a,r5
        mov     r7,a
        mov     a,r4
        addc    a,r6
        mov     r6,a
        mov     a,#0x99
        add     a,r7
        mov     dpl,a
        mov     a,#0x06
        addc    a,r6
        mov     dph,a
        mov     a,r3
        movx    @dptr,a
        mov     dptr,#0x0690
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        jnz     l_2c08
        mov     dptr,#0x068f
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        sjmp    l_2c08
l_2c4f:
        mov     dptr,#0x0696
        movx    a,@dptr
        anl     a,#0x03
        xrl     a,#0x03
        jnz     l_2cb1
        mov     dptr,#0x0699
        movx    a,@dptr
        xrl     a,#0x02
        jnz     l_2c74
        inc     dptr
        movx    a,@dptr
        xrl     a,#0x03
        jnz     l_2c74
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0719
        movx    a,@dptr
        clr     c
        subb    a,r7
        jnc     l_2c74
        sjmp    l_2c87
l_2c74:
        mov     dptr,#0x0699
        movx    a,@dptr
        xrl     a,#0x70
        jnz     l_2cb1
        inc     dptr
        movx    a,@dptr
        cjne    a,#0x12,l_2cb1
        mov     dptr,#0x0719
        movx    a,@dptr
        jnz     l_2cb1
l_2c87:
        mov     dptr,#0x068c
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        add     a,#0x00
        mov     r1,a
        mov     a,r2
        addc    a,#0x01
        mov     r0,ar1
        mov     r4,a
        mov     r5,ar3
        mov     r3,#0x01
        mov     r2,#0x06
        mov     r1,#0x99
        mov     r6,#0x00
        mov     r7,#0x80
        lcall   c51_copy
        mov     dptr,#0x069b
        movx    a,@dptr
        mov     dptr,#0x0719
        movx    @dptr,a
l_2cb1:
        mov     dptr,#0x0696
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        jnz     l_2cbf
        mov     dptr,#0x0695
        movx    a,@dptr
        inc     a
        movx    @dptr,a
l_2cbf:
        ljmp    l_2b6b
l_2cc2:
        ret

; 出力1のモニターから、DDCでEDIDを読む。
        .org    0x2cc3
edid_read_tx1:
        mov     dptr,#0x068c
        mov     a,r3
        movx    @dptr,a
        inc     dptr
        mov     a,r2
        movx    @dptr,a
        inc     dptr
        mov     a,r1
        movx    @dptr,a
        clr     a
        inc     dptr
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        mov     r0,#0x99
        mov     r4,#0x06
        mov     r5,#0x01
        mov     r3,#0xff
        mov     r2,#>t_525a
        mov     r1,#<t_525a
        mov     r6,a
        mov     r7,#0x80
        lcall   c51_copy
        clr     a
        mov     dptr,#0x0719
        movx    @dptr,a
        mov     dptr,#0xee06
        movx    a,@dptr
        anl     a,#0xf7
        movx    @dptr,a
        mov     dptr,#0xee9f
        movx    a,@dptr
        anl     a,#0xbf
        movx    @dptr,a
        mov     dptr,#0xee78
        movx    a,@dptr
        orl     a,#0x10
        movx    @dptr,a
        mov     dptr,#0xee09
        movx    a,@dptr
        anl     a,#0x7f
        movx    @dptr,a
        mov     dptr,#0xeed6
        movx    a,@dptr
        anl     a,#0xfe
        movx    @dptr,a
        mov     dptr,#0xee04
        mov     a,#0xa0
        movx    @dptr,a
        clr     a
        mov     dptr,#0x0695
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
l_2d2a:
        mov     dptr,#0x0695
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        clr     c
        subb    a,#0x08
        mov     a,r6
        subb    a,#0x00
        jc      l_2d3d
        ljmp    l_2df9
l_2d3d:
        mov     a,r7
        swap    a
        rlc     a
        anl     a,#0xe0
        mov     dptr,#0xee9d
        movx    @dptr,a
        mov     dptr,#0xee9e
        mov     a,#0x20
        movx    @dptr,a
        mov     dptr,#0xee9f
        mov     a,#0x84
        movx    @dptr,a
        mov     r7,#0x01
        mov     r6,#0x00
        lcall   delay_us
        mov     dptr,#0xee9f
        mov     a,#0x9c
        movx    @dptr,a
        clr     a
        mov     dptr,#0x0697
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
l_2d66:
        mov     dptr,#0xee30
        movx    a,@dptr
        jb      acc.0,l_2d91
        mov     r7,#0x01
        mov     r6,#0x00
        lcall   delay_ms
        mov     dptr,#0x0698
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        jnz     l_2d82
        mov     dptr,#0x0697
        movx    a,@dptr
        inc     a
        movx    @dptr,a
l_2d82:
        clr     c
        mov     dptr,#0x0698
        movx    a,@dptr
        subb    a,#0x96
        mov     dptr,#0x0697
        movx    a,@dptr
        subb    a,#0x00
        jc      l_2d66
l_2d91:
        clr     a
        mov     dptr,#0x068f
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
l_2d98:
        mov     dptr,#0x068f
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        clr     c
        subb    a,#0x20
        mov     a,r4
        subb    a,#0x00
        jnc     l_2de8
        mov     dptr,#0xeee0
        movx    a,@dptr
        mov     r7,a
        push    ar7
        mov     dptr,#0x0695
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r0,#0x05
l_2db8:
        clr     c
        rlc     a
        xch     a,r6
        rlc     a
        xch     a,r6
        djnz    r0,l_2db8
        add     a,r5
        mov     r7,a
        mov     a,r4
        addc    a,r6
        mov     r6,a
        mov     dptr,#0x068c
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dpl,r7
        mov     dph,r6
        pop     acc
        lcall   c51_cstoptr
        mov     dptr,#0x0690
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        jnz     l_2d98
        mov     dptr,#0x068f
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        sjmp    l_2d98
l_2de8:
        mov     dptr,#0x0696
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        jnz     l_2df6
        mov     dptr,#0x0695
        movx    a,@dptr
        inc     a
        movx    @dptr,a
l_2df6:
        ljmp    l_2d2a
l_2df9:
        mov     dptr,#0x068c
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x007e
        lcall   c51_cldoptr
        mov     r7,a
        mov     dptr,#0x04c1
        movx    @dptr,a
        cjne    r7,#0x01,l_2e1a
        lcall   f_9ac9
        mov     dptr,#0x04c1
        mov     a,r7
        movx    @dptr,a
l_2e1a:
        mov     dptr,#0x04c1
        movx    a,@dptr
        mov     r7,a
        setb    c
        subb    a,#0x01
        jnc     l_2e27
        ljmp    l_2f97
l_2e27:
        mov     a,r7
        subb    a,#0x08
        jc      l_2e2f
        ljmp    l_2f97
l_2e2f:
        mov     dptr,#0xee0d
        mov     a,#0xa0
        movx    @dptr,a
        mov     dptr,#0xee04
        movx    @dptr,a
        clr     a
        mov     dptr,#0x0695
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
l_2e40:
        mov     dptr,#0x04c1
        movx    a,@dptr
        add     a,#0xff
        mov     r7,a
        clr     a
        addc    a,#0xff
        mov     r6,a
        mov     a,r7
        mov     r0,#0x02
l_2e4e:
        clr     c
        rlc     a
        xch     a,r6
        rlc     a
        xch     a,r6
        djnz    r0,l_2e4e
        mov     r7,a
        mov     dptr,#0x0695
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        clr     c
        subb    a,r7
        mov     a,r4
        subb    a,r6
        jc      l_2e67
        ljmp    l_2f97
l_2e67:
        mov     dptr,#0xee0d
        movx    a,@dptr
        anl     a,#0xf0
        mov     r7,a
        movx    @dptr,a
        mov     r3,a
        mov     a,r5
        mov     r6,ar4
        mov     r0,#0x03
l_2e75:
        xch     a,r6
        clr     c
        rrc     a
        xch     a,r6
        rrc     a
        djnz    r0,l_2e75
        inc     a
        orl     a,r3
        mov     dptr,#0xee0d
        movx    @dptr,a
        mov     a,r5
        swap    a
        rlc     a
        anl     a,#0xe0
        mov     dptr,#0xee9d
        movx    @dptr,a
        mov     dptr,#0xee9e
        mov     a,#0x20
        movx    @dptr,a
        mov     dptr,#0xee9f
        mov     a,#0x90
        movx    @dptr,a
        mov     r7,#0x0a
        mov     r6,#0x00
        lcall   delay_us
        mov     dptr,#0xee9f
        mov     a,#0x9c
        movx    @dptr,a
        clr     a
        mov     dptr,#0x0697
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
l_2eab:
        mov     dptr,#0xee30
        movx    a,@dptr
        jb      acc.0,l_2ed6
        mov     r7,#0x64
        mov     r6,#0x00
        lcall   delay_us
        mov     dptr,#0x0698
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        jnz     l_2ec7
        mov     dptr,#0x0697
        movx    a,@dptr
        inc     a
        movx    @dptr,a
l_2ec7:
        clr     c
        mov     dptr,#0x0698
        movx    a,@dptr
        subb    a,#0x96
        mov     dptr,#0x0697
        movx    a,@dptr
        subb    a,#0x00
        jc      l_2eab
l_2ed6:
        clr     a
        mov     dptr,#0x068f
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
l_2edd:
        mov     dptr,#0x068f
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        clr     c
        subb    a,#0x20
        mov     a,r4
        subb    a,#0x00
        jnc     l_2f24
        mov     dptr,#0xeee0
        movx    a,@dptr
        mov     r3,a
        mov     r6,#0x00
        mov     dptr,#0x0696
        movx    a,@dptr
        anl     a,#0x03
        mov     r0,#0x05
l_2efc:
        clr     c
        rlc     a
        xch     a,r6
        rlc     a
        xch     a,r6
        djnz    r0,l_2efc
        add     a,r5
        mov     r7,a
        mov     a,r4
        addc    a,r6
        mov     r6,a
        mov     a,#0x99
        add     a,r7
        mov     dpl,a
        mov     a,#0x06
        addc    a,r6
        mov     dph,a
        mov     a,r3
        movx    @dptr,a
        mov     dptr,#0x0690
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        jnz     l_2edd
        mov     dptr,#0x068f
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        sjmp    l_2edd
l_2f24:
        mov     dptr,#0x0696
        movx    a,@dptr
        anl     a,#0x03
        xrl     a,#0x03
        jnz     l_2f86
        mov     dptr,#0x0699
        movx    a,@dptr
        xrl     a,#0x02
        jnz     l_2f49
        inc     dptr
        movx    a,@dptr
        xrl     a,#0x03
        jnz     l_2f49
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0719
        movx    a,@dptr
        clr     c
        subb    a,r7
        jnc     l_2f49
        sjmp    l_2f5c
l_2f49:
        mov     dptr,#0x0699
        movx    a,@dptr
        xrl     a,#0x70
        jnz     l_2f86
        inc     dptr
        movx    a,@dptr
        cjne    a,#0x12,l_2f86
        mov     dptr,#0x0719
        movx    a,@dptr
        jnz     l_2f86
l_2f5c:
        mov     dptr,#0x068c
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        add     a,#0x00
        mov     r1,a
        mov     a,r2
        addc    a,#0x01
        mov     r0,ar1
        mov     r4,a
        mov     r5,ar3
        mov     r3,#0x01
        mov     r2,#0x06
        mov     r1,#0x99
        mov     r6,#0x00
        mov     r7,#0x80
        lcall   c51_copy
        mov     dptr,#0x069b
        movx    a,@dptr
        mov     dptr,#0x0719
        movx    @dptr,a
l_2f86:
        mov     dptr,#0x0696
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        jnz     l_2f94
        mov     dptr,#0x0695
        movx    a,@dptr
        inc     a
        movx    @dptr,a
l_2f94:
        ljmp    l_2e40
l_2f97:
        ret

; モニターのEDIDからPCに見せるEDIDを作る。
        .org    0x2f98
edid_build:
        mov     dptr,#0x04ff
        mov     a,r7
        movx    @dptr,a
        clr     a
        inc     dptr
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        mov     a,r5
        cjne    a,#0x01,l_2fc7
        mov     a,r3
        anl     a,#0x01
        mov     r7,a
        add     a,#<0x0bed
        mov     dpl,a
        clr     a
        addc    a,#>0x0bed
        mov     dph,a
        clr     a
        movx    @dptr,a
        mov     a,#0xc0
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#0x04
        mov     dph,a
        clr     a
        movx    @dptr,a
        mov     r7,a
        ret
l_2fc7:
        mov     dptr,#0x0bed
        movx    a,@dptr
        jz      l_2fd4
        inc     dptr
        movx    a,@dptr
        jz      l_2fd4
        ljmp    l_325a
l_2fd4:
        clr     a
        mov     dptr,#0x0502
        movx    @dptr,a
l_2fd9:
        mov     dptr,#0x0502
        movx    a,@dptr
        mov     r7,a
        clr     c
        subb    a,#0x02
        jc      l_2fe6
        ljmp    l_3180
l_2fe6:
        mov     a,#0xed
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#0x0b
        mov     dph,a
        movx    a,@dptr
        jz      l_2ff6
        ljmp    l_310f
l_2ff6:
        mov     dptr,#0x0503
        movx    @dptr,a
l_2ffa:
        mov     dptr,#0x04ff
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0502
        movx    a,@dptr
        mov     r5,a
        lcall   f_9709
        mov     dptr,#0x0502
        movx    a,@dptr
        mov     r7,a
        mov     r6,#0x00
        mov     r4,#0x01
        mov     r5,#0x80
        lcall   c51_imul
        mov     a,#0x01
        add     a,r7
        mov     r1,a
        mov     a,#0x00
        addc    a,r6
        mov     r2,a
        mov     r3,#0x01
        movx    a,@dptr
        mov     r5,a
        clr     a
        mov     dptr,#0x0511
        movx    @dptr,a
        lcall   f_b4dc
        mov     dptr,#0x0502
        movx    a,@dptr
        mov     r7,a
        mov     r6,#0x00
        mov     r4,#0x01
        mov     r5,#0x80
        lcall   c51_imul
        mov     a,#0x81
        add     a,r7
        mov     r1,a
        mov     a,#0x00
        addc    a,r6
        mov     r2,a
        mov     r3,#0x01
        movx    a,@dptr
        mov     r5,a
        mov     dptr,#0x0511
        mov     a,#0x01
        movx    @dptr,a
        lcall   f_b4dc
        mov     dptr,#0x0502
        movx    a,@dptr
        mov     r7,a
        mov     r6,#0x00
        mov     r4,#0x01
        mov     r5,#0x80
        lcall   c51_imul
        mov     a,#0x01
        add     a,r7
        mov     r1,a
        mov     a,#0x01
        addc    a,r6
        mov     r2,a
        mov     r3,#0x01
        movx    a,@dptr
        mov     r5,a
        mov     dptr,#0x0511
        mov     a,#0x02
        movx    @dptr,a
        lcall   f_b4dc
        mov     dptr,#0x0502
        movx    a,@dptr
        mov     r7,a
        add     a,#<0x0bed
        mov     dpl,a
        clr     a
        addc    a,#>0x0bed
        mov     dph,a
        push    dph
        push    dpl
        movx    a,@dptr
        mov     r6,a
        push    ar6
        lcall   f_b375
        pop     acc
        orl     a,r7
        pop     dpl
        pop     dph
        movx    @dptr,a
        mov     dptr,#0x0502
        movx    a,@dptr
        mov     r7,a
        add     a,#<0x0bed
        mov     dpl,a
        clr     a
        addc    a,#>0x0bed
        mov     dph,a
        push    dph
        push    dpl
        movx    a,@dptr
        mov     r6,a
        push    ar6
        lcall   f_be43
        mov     a,r7
        add     a,acc
        mov     r7,a
        pop     acc
        orl     a,r7
        pop     dpl
        pop     dph
        movx    @dptr,a
        mov     dptr,#0x0502
        movx    a,@dptr
        mov     r7,a
        add     a,#<0x0bed
        mov     dpl,a
        clr     a
        addc    a,#>0x0bed
        mov     dph,a
        push    dph
        push    dpl
        movx    a,@dptr
        mov     r6,a
        push    ar6
        lcall   f_b833
        mov     a,r7
        add     a,acc
        add     a,acc
        mov     r7,a
        pop     acc
        orl     a,r7
        pop     dpl
        pop     dph
        movx    @dptr,a
        mov     dptr,#0x0502
        movx    a,@dptr
        mov     r7,a
        mov     r3,#0x01
        mov     r2,#0x04
        mov     r1,#0xd1
        lcall   tx_print_hdcp
        mov     dptr,#0x0502
        movx    a,@dptr
        add     a,#<0x0bed
        mov     dpl,a
        clr     a
        addc    a,#>0x0bed
        mov     dph,a
        movx    a,@dptr
        anl     a,#0x03
        xrl     a,#0x03
        jz      l_3177
        mov     dptr,#0x0503
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        movx    a,@dptr
        clr     c
        subb    a,#0x03
        jnc     l_310d
        ljmp    l_2ffa
l_310d:
        sjmp    l_3177
l_310f:
        mov     dptr,#0x0502
        movx    a,@dptr
        mov     r7,a
        mov     r6,#0x00
        mov     r4,#0x01
        mov     r5,#0x80
        lcall   c51_imul
        mov     a,#0x01
        add     a,r7
        mov     r1,a
        mov     a,#0x00
        addc    a,r6
        mov     r2,a
        mov     r3,#0x01
        movx    a,@dptr
        mov     r5,a
        clr     a
        mov     dptr,#0x0511
        movx    @dptr,a
        lcall   f_b4dc
        mov     dptr,#0x0502
        movx    a,@dptr
        mov     r7,a
        mov     r6,#0x00
        mov     r4,#0x01
        mov     r5,#0x80
        lcall   c51_imul
        mov     a,#0x81
        add     a,r7
        mov     r1,a
        mov     a,#0x00
        addc    a,r6
        mov     r2,a
        mov     r3,#0x01
        movx    a,@dptr
        mov     r5,a
        mov     dptr,#0x0511
        mov     a,#0x01
        movx    @dptr,a
        lcall   f_b4dc
        mov     dptr,#0x0502
        movx    a,@dptr
        mov     r7,a
        mov     r6,#0x00
        mov     r4,#0x01
        mov     r5,#0x80
        lcall   c51_imul
        mov     a,#0x01
        add     a,r7
        mov     r1,a
        mov     a,#0x01
        addc    a,r6
        mov     r2,a
        mov     r3,#0x01
        movx    a,@dptr
        mov     r5,a
        mov     dptr,#0x0511
        mov     a,#0x02
        movx    @dptr,a
        lcall   f_b4dc
l_3177:
        mov     dptr,#0x0502
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        ljmp    l_2fd9
l_3180:
        mov     dptr,#0x04de
        movx    a,@dptr
        jnz     l_31c1
        mov     r3,#0x01
        mov     r2,#0x0b
        mov     r1,#0xed
        mov     dptr,#0x04ff
        movx    a,@dptr
        mov     r5,a
        lcall   f_074e
        mov     dptr,#0x0501
        mov     a,r7
        movx    @dptr,a
        mov     r3,#0x01
        mov     r2,#0x04
        mov     r1,#0xc0
        lcall   f_cae5
        mov     dptr,#0x04ff
        movx    a,@dptr
        xrl     a,#0x05
        jz      l_31b7
        mov     dptr,#0x04e1
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0501
        movx    a,@dptr
        mov     r5,a
        lcall   f_b289
l_31b7:
        clr     a
        mov     r7,a
        lcall   f_deff
        mov     r7,#0x01
        lcall   f_deff
l_31c1:
        mov     r3,#0xff
        mov     r2,#>s_c9d9
        mov     r1,#<s_c9d9             ; "BlockNum=%bx %bx %bx"
        mov     dptr,#0x04c0
        movx    a,@dptr
        mov     dptr,#0x0721
        movx    @dptr,a
        mov     dptr,#0x04c1
        movx    a,@dptr
        mov     dptr,#0x0722
        movx    @dptr,a
        mov     dptr,#tick
        movx    a,@dptr
        mov     dptr,#0x0723
        movx    @dptr,a
        lcall   printf
        mov     r3,#0xff
        mov     r2,#>s_c9f0
        mov     r1,#<s_c9f0             ; "EDID=%.2bx,%.2bx"
        mov     dptr,#0x0bed
        movx    a,@dptr
        mov     dptr,#0x0721
        movx    @dptr,a
        mov     dptr,#0x0bee
        movx    a,@dptr
        mov     dptr,#0x0722
        movx    @dptr,a
        lcall   printf
        lcall   f_716d
        mov     r2,#0x03
        mov     r1,#0x01
        lcall   f_c330
        mov     r7,#0x02
        lcall   f_deff
        clr     a
        mov     r7,a
        lcall   f_d580
        mov     dptr,#0x0beb
        movx    a,@dptr
        xrl     a,r6
        jnz     l_3219
        inc     dptr
        movx    a,@dptr
        xrl     a,r7
l_3219:
        jz      l_3229
        mov     dptr,#0x0beb
        mov     a,r6
        movx    @dptr,a
        inc     dptr
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0x0500
        mov     a,#0x01
        movx    @dptr,a
l_3229:
        mov     dptr,#0x0bed
        movx    a,@dptr
        anl     a,#0x03
        xrl     a,#0x03
        jnz     l_325a
        mov     r3,#0x01
        mov     r2,#0x00
        mov     r1,#0x01
        mov     dptr,#0x0511
        movx    @dptr,a
        mov     r5,a
        lcall   f_b4dc
        lcall   f_b4ce
        mov     r3,#0x01
        mov     r2,#0x01
        mov     r1,#0x01
        mov     dptr,#0x0511
        mov     a,#0x02
        movx    @dptr,a
        clr     a
        mov     r5,a
        lcall   f_b4dc
        clr     a
        mov     r7,a
        lcall   cec_print_addr
l_325a:
        mov     dptr,#0x0500
        movx    a,@dptr
        mov     r7,a
        ret

        .org    0x3260
f_3260:
        mov     dptr,#0x050b
        movx    a,@dptr
        mov     r5,a

        .org    0x3265
f_3265:
        mov     dptr,#0x050c
        lcall   f_a479
        clr     a
        mov     dptr,#0x050e
        movx    @dptr,a
l_3270:
        mov     dptr,#0x084a
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x050e
        movx    a,@dptr
        mov     r6,a
        clr     c
        subb    a,r7
        jc      l_3281
        ljmp    l_34c1
l_3281:
        mov     a,#0x4b
        add     a,r6
        mov     dpl,a
        clr     a
        addc    a,#0x08
        mov     dph,a
        movx    a,@dptr
        xrl     a,#0x07
        jz      l_3293
        ljmp    l_34b8
l_3293:
        mov     dptr,#0x050e
        movx    a,@dptr
        add     a,#<0x085a
        mov     dpl,a
        clr     a
        addc    a,#>0x085a
        mov     dph,a
        movx    a,@dptr
        mov     dptr,#0x0512
        movx    @dptr,a
        add     a,#<0x074a
        mov     dpl,a
        clr     a
        addc    a,#>0x074a
        mov     dph,a
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0510
        movx    @dptr,a
        mov     dptr,#0x050c
        movx    a,@dptr
        mov     r6,a
        mov     a,r7
        xrl     a,r6
        jz      l_32c0
        ljmp    l_34b8
l_32c0:
        mov     dptr,#0x0516
        movx    @dptr,a
        mov     dptr,#0x050f
        movx    @dptr,a
l_32c8:
        mov     dptr,#0x0878
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x050f
        movx    a,@dptr
        mov     r6,a
        clr     c
        subb    a,r7
        jc      l_32d9
        ljmp    l_33ea
l_32d9:
        mov     a,#0x79
        add     a,r6
        mov     dpl,a
        clr     a
        addc    a,#0x08
        mov     dph,a
        movx    a,@dptr
        xrl     a,#0x07
        jz      l_32eb
        ljmp    l_33e1
l_32eb:
        mov     a,#0x88
        add     a,r6
        mov     dpl,a
        clr     a
        addc    a,#0x08
        mov     dph,a
        movx    a,@dptr
        mov     dptr,#0x0513
        movx    @dptr,a
        add     a,#<0x07ca
        mov     dpl,a
        clr     a
        addc    a,#>0x07ca
        mov     dph,a
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0511
        movx    @dptr,a
        mov     dptr,#0x0510
        movx    a,@dptr
        xrl     a,r7
        jz      l_3313
        ljmp    l_33e1
l_3313:
        mov     dptr,#0x0516
        inc     a
        movx    @dptr,a
        mov     dptr,#0x050c
        movx    a,@dptr
        cjne    a,#0x78,l_333f
        mov     dptr,#tick
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0512
        movx    a,@dptr
        add     a,#<0x074b
        mov     dpl,a
        clr     a
        addc    a,#>0x074b
        mov     dph,a
        mov     a,r7
        movx    @dptr,a
        mov     r3,#0xff
        mov     r2,#>s_acd5
        mov     r1,#<s_acd5             ; "***EEODB***"
        lcall   printf
        ljmp    l_33e1
l_333f:
        mov     dptr,#0x050f
        movx    a,@dptr
        add     a,#<0x0897
        mov     dpl,a
        clr     a
        addc    a,#>0x0897
        mov     dph,a
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x050e
        movx    a,@dptr
        add     a,#<0x0869
        mov     dpl,a
        clr     a
        addc    a,#>0x0869
        mov     dph,a
        movx    a,@dptr
        mov     r6,a
        clr     c
        subb    a,r7
        jnc     l_3365
        mov     r7,ar6
        sjmp    l_3365
l_3365:
        mov     dptr,#0x0515
        mov     a,r7
        movx    @dptr,a
        clr     a
        mov     dptr,#0x0514
        movx    @dptr,a
l_336f:
        mov     dptr,#0x0515
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0514
        movx    a,@dptr
        clr     c
        subb    a,r7
        jnc     l_33b1
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0512
        movx    a,@dptr
        add     a,r7
        add     a,#<0x074a
        mov     dpl,a
        clr     a
        addc    a,#>0x074a
        mov     dph,a
        push    dph
        push    dpl
        movx    a,@dptr
        mov     r6,a
        mov     dptr,#0x0513
        movx    a,@dptr
        add     a,r7
        add     a,#<0x07ca
        mov     dpl,a
        clr     a
        addc    a,#>0x07ca
        mov     dph,a
        movx    a,@dptr
        mov     r7,a
        mov     a,r6
        anl     a,r7
        pop     dpl
        pop     dph
        movx    @dptr,a
        mov     dptr,#0x0514
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        sjmp    l_336f
l_33b1:
        mov     dptr,#0x050e
        movx    a,@dptr
        add     a,#<0x0869
        mov     dpl,a
        clr     a
        addc    a,#>0x0869
        mov     dph,a
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0514
        movx    a,@dptr
        mov     r6,a
        clr     c
        subb    a,r7
        jnc     l_33e1
        mov     dptr,#0x0512
        movx    a,@dptr
        add     a,r6
        add     a,#<0x074a
        mov     dpl,a
        clr     a
        addc    a,#>0x074a
        mov     dph,a
        clr     a
        movx    @dptr,a
        mov     dptr,#0x0514
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        sjmp    l_33b1
l_33e1:
        mov     dptr,#0x050f
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        ljmp    l_32c8
l_33ea:
        mov     dptr,#0x0516
        movx    a,@dptr
        jz      l_33f3
        ljmp    l_34b8
l_33f3:
        mov     dptr,#0x050d
        movx    a,@dptr
        jnz     l_3433
        inc     dptr
        movx    a,@dptr
        add     a,#<0x0869
        mov     dpl,a
        clr     a
        addc    a,#>0x0869
        mov     dph,a
        movx    a,@dptr
        mov     r7,a
        mov     r6,#0x00
        mov     r5,#0x00
        mov     dptr,#0x0512
        movx    a,@dptr
        add     a,#0x4a
        mov     r1,a
        clr     a
        addc    a,#0x07
        mov     r2,a
        mov     r3,#0x01
        lcall   c51_memset
        mov     r6,#0x00
        mov     r7,#0x01
        mov     r5,#0x21
        mov     dptr,#0x0512
        movx    a,@dptr
        add     a,#0x4a
        mov     r1,a
        clr     a
        addc    a,#0x07
        mov     r2,a
        mov     r3,#0x01
        lcall   c51_memset
        ljmp    l_34b8
l_3433:
        mov     dptr,#0x050e
        movx    a,@dptr
        add     a,#<0x0869
        mov     dpl,a
        clr     a
        addc    a,#>0x0869
        mov     dph,a
        movx    a,@dptr
        inc     a
        mov     dptr,#0x0515
        movx    @dptr,a
        mov     dptr,#0x0512
        movx    a,@dptr
        dec     a
        mov     dptr,#0x0514
        movx    @dptr,a
l_344f:
        mov     dptr,#0x0515
        movx    a,@dptr
        mov     r7,a
        clr     c
        mov     a,#0x7f
        subb    a,r7
        mov     r6,a
        mov     dptr,#0x0514
        movx    a,@dptr
        mov     r5,a
        setb    c
        subb    a,r6
        jnc     l_3483
        mov     a,r5
        add     a,r7
        add     a,#<0x074a
        mov     dpl,a
        clr     a
        addc    a,#>0x074a
        mov     dph,a
        movx    a,@dptr
        mov     r7,a
        mov     a,#0x4a
        add     a,r5
        mov     dpl,a
        clr     a
        addc    a,#0x07
        mov     dph,a
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0x0514
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        sjmp    l_344f
l_3483:
        mov     dptr,#0x0514
        mov     a,#0x7f
        movx    @dptr,a
l_3489:
        mov     dptr,#0x0515
        movx    a,@dptr
        mov     r7,a
        clr     c
        mov     a,#0x7f
        subb    a,r7
        mov     r6,a
        mov     dptr,#0x0514
        movx    a,@dptr
        mov     r5,a
        setb    c
        subb    a,r6
        jc      l_34b0
        mov     a,#0x4a
        add     a,r5
        mov     dpl,a
        clr     a
        addc    a,#0x07
        mov     dph,a
        clr     a
        movx    @dptr,a
        mov     dptr,#0x0514
        movx    a,@dptr
        dec     a
        movx    @dptr,a
        sjmp    l_3489
l_34b0:
        mov     dptr,#0x074c
        movx    a,@dptr
        clr     c
        subb    a,r7
        movx    @dptr,a
        ret
l_34b8:
        mov     dptr,#0x050e
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        ljmp    l_3270
l_34c1:
        ret

        .org    0x34c2
f_34c2:
        mov     dptr,#0x0522
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0x0525
        mov     a,#0x12
        movx    @dptr,a
        mov     dptr,#0x0522
        movx    a,@dptr
        mov     b,#0x80
        mul     ab
        add     a,#<0x074c
        mov     dpl,a
        clr     a
        addc    a,#>0x074c
        mov     dph,a
        movx    a,@dptr
        mov     r7,a
        clr     c
        subb    a,#0x7e
        jnc     l_34e7
        sjmp    l_34e9
l_34e7:
        mov     r7,#0x7e
l_34e9:
        mov     dptr,#0x0527
        mov     a,r7
        movx    @dptr,a
        clr     c
        mov     a,#0x7e
        subb    a,r7
        mov     r7,a
        clr     a
        subb    a,#0x00
        mov     r6,a
        mov     dptr,#0x0525
        movx    a,@dptr
        mov     r5,a
        mov     r4,#0x00
        lcall   c51_uidiv
        inc     dptr
        mov     a,r7
        movx    @dptr,a
        setb    c
        subb    a,#0x01
        jnc     l_350c
        ljmp    l_36c8
l_350c:
        clr     a
        mov     dptr,#0x0523
        movx    @dptr,a
l_3511:
        mov     dptr,#0x0526
        movx    a,@dptr
        dec     a
        mov     r7,a
        mov     dptr,#0x0523
        movx    a,@dptr
        clr     c
        subb    a,r7
        jc      l_3522
        ljmp    l_36c8
l_3522:
        mov     dptr,#0x0522
        movx    a,@dptr
        mov     b,#0x80
        mul     ab
        add     a,#0x4a
        mov     r1,a
        mov     a,#0x07
        addc    a,b
        mov     r2,a
        mov     r3,#0x01
        mov     dptr,#0x0525
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0523
        movx    a,@dptr
        mov     b,r7
        mul     ab
        mov     r7,a
        mov     dptr,#0x0527
        movx    a,@dptr
        add     a,r7
        add     a,r1
        mov     r1,a
        clr     a
        addc    a,r2
        mov     r2,a
        push    ar3
        mov     dptr,#0x0542
        mov     a,r3
        movx    @dptr,a
        inc     dptr
        mov     a,#0x05
        movx    @dptr,a
        inc     dptr
        mov     a,#0x28
        movx    @dptr,a
        pop     ar3
        mov     r7,#0x01
        lcall   f_20f6
        mov     dptr,#0x0523
        movx    a,@dptr
        inc     a
        inc     dptr
        movx    @dptr,a
l_3568:
        mov     dptr,#0x0526
        movx    a,@dptr
        dec     a
        mov     r7,a
        mov     dptr,#0x0524
        movx    a,@dptr
        setb    c
        subb    a,r7
        jc      l_3579
        ljmp    l_36bf
l_3579:
        mov     dptr,#0x0522
        movx    a,@dptr
        mov     b,#0x80
        mul     ab
        add     a,#0x4a
        mov     r1,a
        mov     a,#0x07
        addc    a,b
        mov     r2,a
        mov     r3,#0x01
        mov     dptr,#0x0525
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0524
        movx    a,@dptr
        mov     b,r7
        mul     ab
        mov     r7,a
        mov     dptr,#0x0527
        movx    a,@dptr
        add     a,r7
        add     a,r1
        mov     r1,a
        clr     a
        addc    a,r2
        mov     r2,a
        push    ar3
        mov     dptr,#0x0542
        mov     a,r3
        movx    @dptr,a
        inc     dptr
        mov     a,#0x05
        movx    @dptr,a
        inc     dptr
        mov     a,#0x2a
        movx    @dptr,a
        pop     ar3
        mov     r7,#0x01
        lcall   f_20f6
        mov     dptr,#0x052a
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        clr     c
        mov     dptr,#0x0529
        movx    a,@dptr
        subb    a,r7
        mov     dptr,#0x0528
        movx    a,@dptr
        subb    a,r6
        jc      l_35d0
        ljmp    l_36b6
l_35d0:
        mov     dptr,#0x0525
        movx    a,@dptr
        mov     r7,a
        mov     r6,#0x00
        push    ar6
        push    ar7
        mov     dptr,#0x0522
        movx    a,@dptr
        mov     b,#0x80
        mul     ab
        add     a,#0x4a
        mov     r1,a
        mov     a,#0x07
        addc    a,b
        mov     r2,a
        mov     r3,#0x01
        inc     dptr
        movx    a,@dptr
        mov     b,#0x12
        mul     ab
        mov     r7,a
        mov     dptr,#0x0527
        movx    a,@dptr
        add     a,r7
        add     a,r1
        mov     r1,a
        clr     a
        addc    a,r2
        mov     r2,a
        mov     r0,#0x2c
        mov     r4,#0x05
        mov     r5,#0x01
        pop     ar7
        pop     ar6
        lcall   c51_copy
        mov     dptr,#0x0525
        movx    a,@dptr
        mov     r7,a
        mov     r6,#0x00
        push    ar6
        push    ar7
        mov     dptr,#0x0522
        movx    a,@dptr
        mov     b,#0x80
        mul     ab
        mov     r7,a
        mov     r6,b
        add     a,#0x4a
        mov     r1,a
        mov     a,#0x07
        addc    a,r6
        mov     r2,a
        mov     r3,#0x01
        mov     dptr,#0x0525
        movx    a,@dptr
        mov     r5,a
        mov     dptr,#0x0524
        movx    a,@dptr
        mov     b,r5
        mul     ab
        mov     r5,a
        mov     dptr,#0x0527
        movx    a,@dptr
        add     a,r5
        add     a,r1
        mov     r1,a
        clr     a
        addc    a,r2
        mov     r2,a
        push    ar2
        push    ar1
        mov     a,#0x4a
        add     a,r7
        mov     r1,a
        mov     a,#0x07
        addc    a,r6
        mov     r2,a
        mov     dptr,#0x0525
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0523
        movx    a,@dptr
        mov     b,r7
        mul     ab
        mov     r7,a
        mov     dptr,#0x0527
        movx    a,@dptr
        add     a,r7
        add     a,r1
        mov     r1,a
        clr     a
        addc    a,r2
        mov     r0,ar1
        mov     r4,a
        mov     r5,#0x01
        pop     ar1
        pop     ar2
        pop     ar7
        pop     ar6
        lcall   c51_copy
        mov     dptr,#0x0525
        movx    a,@dptr
        mov     r7,a
        mov     r6,#0x00
        push    ar6
        push    ar7
        mov     dptr,#0x0522
        movx    a,@dptr
        mov     b,#0x80
        mul     ab
        add     a,#0x4a
        mov     r1,a
        mov     a,#0x07
        addc    a,b
        mov     r2,a
        mov     dptr,#0x0525
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0524
        movx    a,@dptr
        mov     b,r7
        mul     ab
        mov     r7,a
        mov     dptr,#0x0527
        movx    a,@dptr
        add     a,r7
        add     a,r1
        mov     r1,a
        clr     a
        addc    a,r2
        mov     r0,ar1
        mov     r4,a
        mov     r5,#0x01
        mov     r3,#0x01
        mov     r2,#0x05
        mov     r1,#0x2c
        pop     ar7
        pop     ar6
        lcall   c51_copy
l_36b6:
        mov     dptr,#0x0524
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        ljmp    l_3568
l_36bf:
        mov     dptr,#0x0523
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        ljmp    l_3511
l_36c8:
        mov     dptr,#0x0525
        movx    a,@dptr
        mov     r7,a
        inc     dptr
        movx    a,@dptr
        mov     b,r7
        mul     ab
        mov     r7,a
        inc     dptr
        movx    a,@dptr
        add     a,r7
        movx    @dptr,a
l_36d7:
        mov     dptr,#0x0527
        movx    a,@dptr
        mov     r7,a
        clr     c
        subb    a,#0x7e
        jnc     l_3706
        mov     dptr,#0x0522
        movx    a,@dptr
        mov     b,#0x80
        mul     ab
        add     a,#<0x074a
        mov     dpl,a
        clr     a
        addc    a,#>0x074a
        mov     dph,a
        mov     a,dpl
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,dph
        mov     dph,a
        clr     a
        movx    @dptr,a
        mov     dptr,#0x0527
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        sjmp    l_36d7
l_3706:
        ret

        .org    0x3707
f_3707:
        clr     a
        mov     dptr,#0x0746
        movx    @dptr,a
        mov     dptr,#0x0bb8
        movx    a,@dptr
        dec     a
        jz      l_374e
        dec     a
        jz      l_3794
        dec     a
        jnz     l_371c
        ljmp    l_3822
l_371c:
        dec     a
        jnz     l_3722
        ljmp    l_3910
l_3722:
        add     a,#0x04
        jz      l_3729
        ljmp    l_3940
l_3729:
        mov     dptr,#0x0746
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0xe5b5
        movx    a,@dptr
        anl     a,r7
        jz      l_3738
        ljmp    l_3945
l_3738:
        mov     dptr,#tick
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0bb9
        lcall   c51_lstxdata
        sjmp    l_375a
l_374e:
        mov     dptr,#0x0746
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0xe5b5
        movx    a,@dptr
        anl     a,r7
        jz      l_3761
l_375a:
        mov     dptr,#0x0bb8
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        ret
l_3761:
        mov     dptr,#0x0bb9
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        add     a,#0x28
        mov     r7,a
        clr     a
        addc    a,r6
        mov     r6,a
        clr     a
        addc    a,r5
        mov     r5,a
        clr     a
        addc    a,r4
        mov     r4,a
        mov     dptr,#tick
        movx    a,@dptr
        mov     r0,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r3,a
        setb    c
        lcall   f_0e18
        jnc     l_3791
        ljmp    l_3945
l_3791:
        ljmp    l_3940
l_3794:
        mov     dptr,#0x0746
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0xe5b5
        movx    a,@dptr
        anl     a,r7
        jnz     l_37ef
        mov     dptr,#0x0bb9
        inc     dptr
        inc     dptr
        inc     dptr
        movx    a,@dptr
        mov     r3,a
        mov     dptr,#tick
        inc     dptr
        inc     dptr
        inc     dptr
        movx    a,@dptr
        clr     c
        subb    a,r3
        mov     dptr,#0x0747
        movx    @dptr,a
        clr     c
        subb    a,#0x32
        jc      l_37ec
        movx    a,@dptr
        setb    c
        subb    a,#0x46
        jnc     l_37ec
        mov     dptr,#tick
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0bb9
        lcall   c51_lstxdata
        mov     dptr,#0x0bb8
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        mov     dptr,#0x0bbd
        mov     a,#0x01
        movx    @dptr,a
        clr     a
        mov     dptr,#0x0bb7
        movx    @dptr,a
        mov     dptr,#0x0bb5
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        ret
l_37ec:
        ljmp    l_3940
l_37ef:
        mov     dptr,#0x0bb9
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        add     a,#0x50
        mov     r7,a
        clr     a
        addc    a,r6
        mov     r6,a
        clr     a
        addc    a,r5
        mov     r5,a
        clr     a
        addc    a,r4
        mov     r4,a
        mov     dptr,#tick
        movx    a,@dptr
        mov     r0,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r3,a
        setb    c
        lcall   f_0e18
        jnc     l_381f
        ljmp    l_3945
l_381f:
        ljmp    l_3940
l_3822:
        mov     dptr,#0x0bbd
        movx    a,@dptr
        cjne    a,#0x01,l_3840
        mov     dptr,#0x0746
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0xe5b5
        movx    a,@dptr
        anl     a,r7
        jnz     l_3838
        ljmp    l_38e0
l_3838:
        clr     a
        mov     dptr,#0x0bbd
        movx    @dptr,a
        ljmp    l_38e0
l_3840:
        mov     dptr,#0x0746
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0xe5b5
        movx    a,@dptr
        anl     a,r7
        jz      l_384f
        ljmp    l_38e0
l_384f:
        mov     dptr,#0x0bb9
        inc     dptr
        inc     dptr
        inc     dptr
        movx    a,@dptr
        mov     r3,a
        mov     dptr,#tick
        inc     dptr
        inc     dptr
        inc     dptr
        movx    a,@dptr
        clr     c
        subb    a,r3
        mov     dptr,#0x0747
        movx    @dptr,a
        mov     r3,a
        mov     dptr,#tick
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0bb9
        lcall   c51_lstxdata
        mov     dptr,#0x0bbd
        mov     a,#0x01
        movx    @dptr,a
        mov     dptr,#0x0bb7
        movx    a,@dptr
        add     a,acc
        movx    @dptr,a
        mov     a,r3
        setb    c
        subb    a,#0x07
        jc      l_3890
        movx    a,@dptr
        orl     a,#0x01
        movx    @dptr,a
l_3890:
        mov     dptr,#0x0bb5
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        movx    a,@dptr
        cjne    a,#0x08,l_38e0
        mov     dptr,#0x0bb7
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0bb6
        movx    a,@dptr
        add     a,#<0x0bb1
        mov     dpl,a
        clr     a
        addc    a,#>0x0bb1
        mov     dph,a
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0x0bb6
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        clr     a
        mov     dptr,#0x0bb5
        movx    @dptr,a
        mov     dptr,#0x0bb7
        movx    @dptr,a
        mov     dptr,#0x0bb6
        movx    a,@dptr
        clr     c
        subb    a,#0x04
        jc      l_38e0
        mov     dptr,#tick
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0bb9
        lcall   c51_lstxdata
        mov     dptr,#0x0bb8
        movx    a,@dptr
        inc     a
        movx    @dptr,a
l_38e0:
        mov     dptr,#0x0bb9
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        add     a,#0x90
        mov     r7,a
        mov     a,r6
        addc    a,#0x01
        mov     r6,a
        clr     a
        addc    a,r5
        mov     r5,a
        clr     a
        addc    a,r4
        mov     r4,a
        mov     dptr,#tick
        movx    a,@dptr
        mov     r0,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r3,a
        setb    c
        lcall   f_0e18
        jc      l_3945
        sjmp    l_3940
l_3910:
        mov     dptr,#0x0bb9
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        add     a,#0x90
        mov     r7,a
        mov     a,r6
        addc    a,#0x01
        mov     r6,a
        clr     a
        addc    a,r5
        mov     r5,a
        clr     a
        addc    a,r4
        mov     r4,a
        mov     dptr,#tick
        movx    a,@dptr
        mov     r0,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r3,a
        setb    c
        lcall   f_0e18
        jc      l_3945
        sjmp    l_3940
l_3940:
        clr     a
        mov     dptr,#0x0bb8
        movx    @dptr,a
l_3945:
        ret
l_3946:
        mov     dptr,#0x050d
        mov     a,r7
        movx    @dptr,a
        clr     a
        inc     dptr
        movx    @dptr,a
l_394e:
        mov     dptr,#0x084a
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x050e
        movx    a,@dptr
        mov     r6,a
        clr     c
        subb    a,r7
        jc      l_395f
        ljmp    l_3b77
l_395f:
        mov     a,#0x4b
        add     a,r6
        mov     dpl,a
        clr     a
        addc    a,#0x08
        mov     dph,a
        movx    a,@dptr
        xrl     a,#0x03
        jz      l_3971
        ljmp    l_3b6e
l_3971:
        mov     a,#0x69
        add     a,r6
        mov     dpl,a
        clr     a
        addc    a,#0x08
        mov     dph,a
        movx    a,@dptr
        clr     c
        subb    a,#0x06
        jnc     l_3984
        ljmp    l_3b6e
l_3984:
        mov     dptr,#0x050e
        movx    a,@dptr
        add     a,#<0x085a
        mov     dpl,a
        clr     a
        addc    a,#>0x085a
        mov     dph,a
        movx    a,@dptr
        mov     r5,a
        clr     a
        mov     r7,a
        lcall   f_98b0
        lcall   c51_lcase
        .db     >l_39ab,<l_39ab,0x00,0x03,0x0c,0x00
        .db     >l_3a6e,<l_3a6e,0x00,0xd8,0x5d,0xc4
        .db     0x00,0x00,>l_3b6e,<l_3b6e
l_39ab:
        mov     dptr,#0x050f
        mov     a,#0x0a
        movx    @dptr,a
l_39b1:
        mov     dptr,#0x050e
        movx    a,@dptr
        mov     r7,a
        add     a,#<0x0869
        mov     dpl,a
        clr     a
        addc    a,#>0x0869
        mov     dph,a
        movx    a,@dptr
        mov     r6,a
        mov     dptr,#0x050f
        movx    a,@dptr
        clr     c
        subb    a,r6
        jnc     l_3a15
        mov     a,#0x88
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#0x08
        mov     dph,a
        movx    a,@dptr
        mov     r6,a
        mov     dptr,#0x050f
        movx    a,@dptr
        mov     r5,a
        mov     a,r6
        add     a,r5
        add     a,#<0x07ca
        mov     dpl,a
        clr     a
        addc    a,#>0x07ca
        mov     dph,a
        movx    a,@dptr
        mov     r6,a
        mov     a,#0x5a
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#0x08
        mov     dph,a
        movx    a,@dptr
        add     a,r5
        mov     r7,a
        add     a,#<0x074a
        mov     dpl,a
        clr     a
        addc    a,#>0x074a
        mov     dph,a
        movx    a,@dptr
        xrl     a,r6
        jz      l_3a0d
        mov     a,#0x4a
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#0x07
        mov     dph,a
        clr     a
        movx    @dptr,a
l_3a0d:
        mov     dptr,#0x050f
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        sjmp    l_39b1
l_3a15:
        mov     dptr,#0x08a9
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x08a8
        movx    a,@dptr
        anl     a,r7
        mov     r7,a
        mov     dptr,#0x0510
        movx    @dptr,a
        mov     dptr,#0x050e
        movx    a,@dptr
        mov     r6,a
        add     a,#<0x085a
        mov     dpl,a
        clr     a
        addc    a,#>0x085a
        mov     dph,a
        movx    a,@dptr
        add     a,#<0x074f
        mov     dpl,a
        clr     a
        addc    a,#>0x074f
        mov     dph,a
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0x08a7
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x08a6
        movx    a,@dptr
        mov     r5,a
        clr     c
        subb    a,r7
        jnc     l_3a50
        mov     r7,ar5
        sjmp    l_3a50
l_3a50:
        mov     dptr,#0x0510
        mov     a,r7
        movx    @dptr,a
        mov     a,#0x5a
        add     a,r6
        mov     dpl,a
        clr     a
        addc    a,#0x08
        mov     dph,a
        movx    a,@dptr
        add     a,#<0x0750
        mov     dpl,a
        clr     a
        addc    a,#>0x0750
        mov     dph,a
        mov     a,r7
        movx    @dptr,a
        ljmp    l_3b6e
l_3a6e:
        mov     dptr,#0x0749
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0748
        movx    a,@dptr
        mov     r6,a
        clr     c
        subb    a,r7
        jnc     l_3a80
        mov     r7,ar6
        sjmp    l_3a80
l_3a80:
        mov     dptr,#0x0510
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0x050e
        movx    a,@dptr
        mov     r6,a
        add     a,#<0x085a
        mov     dpl,a
        clr     a
        addc    a,#>0x085a
        mov     dph,a
        movx    a,@dptr
        add     a,#<0x074e
        mov     dpl,a
        clr     a
        addc    a,#>0x074e
        mov     dph,a
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0x050d
        movx    a,@dptr
        clr     c
        subb    a,#0x1e
        jnc     l_3ac0
        mov     a,#0x5a
        add     a,r6
        mov     dpl,a
        clr     a
        addc    a,#0x08
        mov     dph,a
        movx    a,@dptr
        add     a,#<0x074f
        mov     dpl,a
        clr     a
        addc    a,#>0x074f
        mov     dph,a
        movx    a,@dptr
        anl     a,#0x7f
        movx    @dptr,a
l_3ac0:
        mov     dptr,#0x050e
        movx    a,@dptr
        mov     r7,a
        add     a,#<0x085a
        mov     dpl,a
        clr     a
        addc    a,#>0x085a
        mov     dph,a
        movx    a,@dptr
        mov     r6,a
        add     a,#<0x0750
        mov     dpl,a
        clr     a
        addc    a,#>0x0750
        mov     dph,a
        movx    a,@dptr
        mov     dptr,#0x0510
        movx    @dptr,a
        anl     a,#0x07
        mov     r5,a
        mov     a,#0x50
        add     a,r6
        mov     dpl,a
        clr     a
        addc    a,#0x07
        mov     dph,a
        mov     a,r5
        movx    @dptr,a
        mov     a,#0x5a
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#0x08
        mov     dph,a
        movx    a,@dptr
        add     a,#0x07
        mov     r7,a
        mov     dptr,#0x050f
        movx    @dptr,a
        mov     dptr,#0x050e
        movx    a,@dptr
        add     a,#<0x0869
        mov     dpl,a
        clr     a
        addc    a,#>0x0869
        mov     dph,a
        movx    a,@dptr
        add     a,#0xf9
        mov     dpl,a
        clr     a
        addc    a,#0xff
        mov     dph,a
        mov     a,#0x4a
        add     a,r7
        mov     r1,a
        clr     a
        addc    a,#0x07
        mov     r2,a
        mov     r3,#0x01
        mov     r5,#0x00
        mov     r6,dph
        mov     r7,dpl
        lcall   c51_memset
        mov     r7,#0x01
        lcall   f_9cdf
        mov     a,r7
        jnz     l_3b6e
        mov     dptr,#0x050e
        movx    a,@dptr
        mov     r7,a
        add     a,#<0x085a
        mov     dpl,a
        clr     a
        addc    a,#>0x085a
        mov     dph,a
        movx    a,@dptr
        add     a,#0x03
        mov     r6,a
        mov     dptr,#0x050f
        movx    @dptr,a
        mov     a,#0x69
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#0x08
        mov     dph,a
        movx    a,@dptr
        add     a,#0xfd
        mov     dpl,a
        clr     a
        addc    a,#0xff
        mov     dph,a
        mov     a,#0x4a
        add     a,r6
        mov     r1,a
        clr     a
        addc    a,#0x07
        mov     r2,a
        mov     r3,#0x01
        mov     r5,#0x00
        mov     r6,dph
        mov     r7,dpl
        lcall   c51_memset
l_3b6e:
        mov     dptr,#0x050e
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        ljmp    l_394e
l_3b77:
        ret

        .org    0x3b78
tx_print_hdcp:
        mov     dptr,#0x0505
        mov     a,r3
        movx    @dptr,a
        inc     dptr
        mov     a,r2
        movx    @dptr,a
        inc     dptr
        mov     a,r1
        movx    @dptr,a
        mov     dptr,#0x0504
        mov     a,r7
        movx    @dptr,a
        clr     a
        mov     dptr,#0x0508
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        mov     a,r7
        dec     a
        jnz     l_3b96
        ljmp    l_3c87
l_3b96:
        inc     a
        jz      l_3b9c
        ljmp    l_3d9a
l_3b9c:
        clr     a
        mov     r7,a
        lcall   tx_has_hpd
        mov     a,r7
        jnz     l_3ba7
        ljmp    l_3d9a
l_3ba7:
        mov     dptr,#0xe141
        movx    a,@dptr
        anl     a,#0xfe
        movx    @dptr,a
        orl     a,#0x01
        movx    @dptr,a
        mov     dptr,#0xeb06
        movx    a,@dptr
        anl     a,#0xf7
        movx    @dptr,a
        mov     dptr,#0xeb9f
        movx    a,@dptr
        anl     a,#0xbf
        movx    @dptr,a
        mov     dptr,#0xeb09
        movx    a,@dptr
        anl     a,#0x7f
        movx    @dptr,a
        mov     dptr,#0xebd6
        movx    a,@dptr
        anl     a,#0xfe
        movx    @dptr,a
        mov     dptr,#0xeb04
        mov     a,#0x74
        movx    @dptr,a
        mov     dptr,#0xeb9d
        mov     a,#0x50
        movx    @dptr,a
        mov     dptr,#0xeb9e
        mov     a,#0x01
        movx    @dptr,a
        mov     dptr,#0xeb9f
        mov     a,#0x84
        movx    @dptr,a
        mov     r7,#0x0a
        mov     r6,#0x00
        lcall   delay_us
        mov     dptr,#0xeb9f
        mov     a,#0x9c
        movx    @dptr,a
        clr     a
        mov     dptr,#0x0508
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
l_3bf9:
        mov     dptr,#0xeb30
        movx    a,@dptr
        jb      acc.0,l_3c24
        mov     r7,#0x05
        mov     r6,#0x00
        lcall   delay_ms
        mov     dptr,#0x0509
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        jnz     l_3c15
        mov     dptr,#0x0508
        movx    a,@dptr
        inc     a
        movx    @dptr,a
l_3c15:
        clr     c
        mov     dptr,#0x0509
        movx    a,@dptr
        subb    a,#0x96
        mov     dptr,#0x0508
        movx    a,@dptr
        subb    a,#0x00
        jc      l_3bf9
l_3c24:
        mov     dptr,#0xebe0
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x050a
        movx    @dptr,a
        cjne    r7,#0x04,l_3c33
        ljmp    l_3d1b
l_3c33:
        mov     dptr,#0x050a
        movx    a,@dptr
        jnz     l_3c62
        mov     dptr,#0xeb30
        movx    a,@dptr
        jb      acc.2,l_3c62
        mov     dptr,#0x0505
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x0504
        movx    a,@dptr
        mov     r7,a
        mov     dpl,a
        mov     dph,#0x00
        mov     a,#0x01
        lcall   c51_cstoptr
        mov     r3,#0xff
        mov     r2,#>s_5164
        mov     r1,#<s_5164             ; "TX%bx HDCP14"
        sjmp    l_3c81
l_3c62:
        mov     dptr,#0x0505
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x0504
        movx    a,@dptr
        mov     r7,a
        mov     dpl,a
        mov     dph,#0x00
        clr     a
        lcall   c51_cstoptr
        mov     r3,#0xff
        mov     r2,#>s_5173
        mov     r1,#<s_5173             ; "TX%bx HDCPNO"
l_3c81:
        mov     dptr,#0x0721
        ljmp    l_3d68
l_3c87:
        mov     r7,#0x01
        lcall   tx_has_hpd
        mov     a,r7
        jnz     l_3c92
        ljmp    l_3d9a
l_3c92:
        mov     dptr,#0xe144
        movx    a,@dptr
        anl     a,#0xfe
        movx    @dptr,a
        orl     a,#0x01
        movx    @dptr,a
        mov     dptr,#0xee06
        movx    a,@dptr
        anl     a,#0xf7
        movx    @dptr,a
        mov     dptr,#0xee9f
        movx    a,@dptr
        anl     a,#0xbf
        movx    @dptr,a
        mov     dptr,#0xee09
        movx    a,@dptr
        anl     a,#0x7f
        movx    @dptr,a
        mov     dptr,#0xeed6
        movx    a,@dptr
        anl     a,#0xfe
        movx    @dptr,a
        mov     dptr,#0xee04
        mov     a,#0x74
        movx    @dptr,a
        mov     dptr,#0xee9d
        mov     a,#0x50
        movx    @dptr,a
        mov     dptr,#0xee9e
        mov     a,#0x01
        movx    @dptr,a
        mov     dptr,#0xee9f
        mov     a,#0x84
        movx    @dptr,a
        mov     r7,#0x0a
        mov     r6,#0x00
        lcall   delay_us
        mov     dptr,#0xee9f
        mov     a,#0x9c
        movx    @dptr,a
        clr     a
        mov     dptr,#0x0508
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
l_3ce4:
        mov     dptr,#0xee30
        movx    a,@dptr
        jb      acc.0,l_3d0f
        mov     r7,#0x05
        mov     r6,#0x00
        lcall   delay_ms
        mov     dptr,#0x0509
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        jnz     l_3d00
        mov     dptr,#0x0508
        movx    a,@dptr
        inc     a
        movx    @dptr,a
l_3d00:
        clr     c
        mov     dptr,#0x0509
        movx    a,@dptr
        subb    a,#0x96
        mov     dptr,#0x0508
        movx    a,@dptr
        subb    a,#0x00
        jc      l_3ce4
l_3d0f:
        mov     dptr,#0xeee0
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x050a
        movx    @dptr,a
        cjne    r7,#0x04,l_3d34
l_3d1b:
        mov     dptr,#0x0505
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x0504
        movx    a,@dptr
        mov     dpl,a
        mov     dph,#0x00
        mov     a,#0x02
        ljmp    c51_cstoptr
l_3d34:
        mov     dptr,#0x050a
        movx    a,@dptr
        mov     r7,a
        jnz     l_3d6b
        mov     dptr,#0xee30
        movx    a,@dptr
        jb      acc.2,l_3d6b
        mov     dptr,#0x0505
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x0504
        movx    a,@dptr
        mov     r6,a
        mov     dpl,a
        mov     dph,#0x00
        mov     a,#0x01
        lcall   c51_cstoptr
        mov     r3,#0xff
        mov     r2,#>s_5182
        mov     r1,#<s_5182             ; "TX%bx HDCP%bx"
        mov     dptr,#0x0721
        mov     a,r6
        movx    @dptr,a
        inc     dptr
l_3d68:
        mov     a,r7
        sjmp    l_3d96
l_3d6b:
        mov     dptr,#0x0505
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x0504
        movx    a,@dptr
        mov     r7,a
        mov     dpl,a
        mov     dph,#0x00
        clr     a
        lcall   c51_cstoptr
        mov     r3,#0xff
        mov     r2,#>s_5182
        mov     r1,#<s_5182             ; "TX%bx HDCP%bx"
        mov     dptr,#0x0721
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0x050a
        movx    a,@dptr
        mov     dptr,#0x0722
l_3d96:
        movx    @dptr,a
        lcall   printf
l_3d9a:
        ret

        .org    0x3d9b
f_3d9b:
        mov     dptr,#0x04fb
        mov     a,r7
        movx    @dptr,a
        clr     a
        inc     dptr
        movx    @dptr,a
        mov     a,r5
        xrl     a,#0x01
        jnz     l_3dfa
        mov     dptr,#tick
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x04fb
        movx    a,@dptr
        mov     r3,a
        add     a,acc
        add     a,acc
        add     a,#<0x0bc2
        mov     dpl,a
        clr     a
        addc    a,#>0x0bc2
        mov     dph,a
        lcall   c51_lstxdata
        mov     a,r3
        add     a,acc
        add     a,#<0x0bbe
        mov     dpl,a
        clr     a
        addc    a,#>0x0bbe
        mov     dph,a
        mov     a,#0x03
        movx    @dptr,a
        inc     dptr
        mov     a,#0x20
        movx    @dptr,a
        mov     a,#0xca
        add     a,r3
        mov     dpl,a
        clr     a
        addc    a,#0x0b
        mov     dph,a
        clr     a
        movx    @dptr,a
        mov     a,#0xcc
        add     a,r3
        mov     dpl,a
        clr     a
        addc    a,#0x0b
        mov     dph,a
        mov     a,#0xff
        movx    @dptr,a
        ljmp    l_3fb6
l_3dfa:
        mov     dptr,#0x04fb
        movx    a,@dptr
        mov     b,#0x04
        mul     ab
        add     a,#0xc2
        mov     r1,a
        mov     a,#0x0b
        addc    a,b
        mov     r2,a
        mov     r3,#0x01
        movx    a,@dptr
        add     a,acc
        add     a,#<0x0bbe
        mov     dpl,a
        clr     a
        addc    a,#>0x0bbe
        mov     dph,a
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        lcall   elapsed
        mov     a,r7
        jnz     l_3e29
        mov     dptr,#0x04fc
        movx    @dptr,a
        mov     r7,a
        ret
l_3e29:
        mov     dptr,#0x04fb
        movx    a,@dptr
        mov     r7,a
        add     a,#<0x0bca
        mov     dpl,a
        clr     a
        addc    a,#>0x0bca
        mov     dph,a
        movx    a,@dptr
        clr     c
        subb    a,#0x05
        jc      l_3e40
        ljmp    l_3ed5
l_3e40:
        mov     a,#<tx_source
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#>tx_source
        mov     dph,a
        movx    a,@dptr
        add     a,#<rx_scdc
        mov     dpl,a
        clr     a
        addc    a,#>rx_scdc
        mov     dph,a
        movx    a,@dptr
        mov     r5,a
        lcall   f_afad
        mov     r7,#0x0a
        mov     r6,#0x00
        lcall   delay_ms
        mov     dptr,#0x04fb
        movx    a,@dptr
        mov     r7,a
        lcall   f_5f80
        mov     a,r7
        jnz     l_3e8a
        mov     dptr,#0x04fb
        movx    a,@dptr
        mov     r7,a
        lcall   f_adb4
        mov     dptr,#0x04fc
        mov     a,#0x01
        movx    @dptr,a
        mov     r3,#0xff
        mov     r2,#>s_d165
        mov     r1,#<s_d165             ; "TX%bx scdc21 fail"
        mov     dptr,#0x04fb
        movx    a,@dptr
        mov     dptr,#0x0721
        movx    @dptr,a
        lcall   printf
l_3e8a:
        mov     dptr,#0x04fb
        movx    a,@dptr
        mov     r7,a
        add     a,#<0x0bca
        mov     dpl,a
        clr     a
        addc    a,#>0x0bca
        mov     dph,a
        movx    a,@dptr
        cjne    a,#0x04,l_3eac
        mov     a,r7
        add     a,acc
        add     a,#<0x0bbe
        mov     dpl,a
        clr     a
        addc    a,#>0x0bbe
        mov     dph,a
        mov     a,#0x4e
        sjmp    l_3ebd
l_3eac:
        mov     dptr,#0x04fb
        movx    a,@dptr
        add     a,acc
        add     a,#<0x0bbe
        mov     dpl,a
        clr     a
        addc    a,#>0x0bbe
        mov     dph,a
        mov     a,#0x03
l_3ebd:
        movx    @dptr,a
        inc     dptr
        mov     a,#0x20
        movx    @dptr,a
        mov     dptr,#0x04fb
        movx    a,@dptr
        mov     r3,a
        add     a,#<0x0bca
        mov     dpl,a
        clr     a
        addc    a,#>0x0bca
        mov     dph,a
        movx    a,@dptr
        inc     a
        ljmp    l_3f96
l_3ed5:
        mov     dptr,#0x04fb
        movx    a,@dptr
        mov     r7,a
        add     a,#<0x0bca
        mov     dpl,a
        clr     a
        addc    a,#>0x0bca
        mov     dph,a
        movx    a,@dptr
        xrl     a,#0x05
        jz      l_3eeb
        ljmp    l_3fb6
l_3eeb:
        mov     r5,#0x03
        lcall   f_9578
        mov     dptr,#0x04fb
        movx    a,@dptr
        mov     r7,a
        add     a,#<0x04d3
        mov     dpl,a
        clr     a
        addc    a,#>0x04d3
        mov     dph,a
        movx    a,@dptr
        mov     r6,a
        mov     a,#0xcc
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#0x0b
        mov     dph,a
        movx    a,@dptr
        xrl     a,r6
        jz      l_3f80
        mov     a,r6
        jz      l_3f23
        mov     dptr,#0x04fb
        movx    a,@dptr
        add     a,#<0x04d3
        mov     dpl,a
        clr     a
        addc    a,#>0x04d3
        mov     dph,a
        movx    a,@dptr
        mov     r5,a
        lcall   f_835b
l_3f23:
        mov     r3,#0xff
        mov     r2,#>s_d179
        mov     r1,#<s_d179             ; "TX%bx HDCP %bx:%bx:%bx"
        mov     dptr,#0x04fb
        movx    a,@dptr
        mov     dptr,#0x0721
        movx    @dptr,a
        add     a,#<0x04cf
        mov     dpl,a
        clr     a
        addc    a,#>0x04cf
        mov     dph,a
        movx    a,@dptr
        mov     dptr,#0x0722
        movx    @dptr,a
        mov     dptr,#0x04fb
        movx    a,@dptr
        mov     r7,a
        add     a,#<0x04d1
        mov     dpl,a
        clr     a
        addc    a,#>0x04d1
        mov     dph,a
        movx    a,@dptr
        mov     dptr,#0x0723
        movx    @dptr,a
        mov     a,#0xd3
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#0x04
        mov     dph,a
        movx    a,@dptr
        mov     dptr,#0x0724
        movx    @dptr,a
        lcall   printf
        mov     dptr,#0x04fb
        movx    a,@dptr
        mov     r7,a
        add     a,#<0x04d3
        mov     dpl,a
        clr     a
        addc    a,#>0x04d3
        mov     dph,a
        movx    a,@dptr
        mov     r6,a
        mov     a,#0xcc
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#0x0b
        mov     dph,a
        mov     a,r6
        movx    @dptr,a
l_3f80:
        mov     dptr,#0x04fb
        movx    a,@dptr
        mov     r3,a
        add     a,acc
        add     a,#<0x0bbe
        mov     dpl,a
        clr     a
        addc    a,#>0x0bbe
        mov     dph,a
        mov     a,#0x0f
        movx    @dptr,a
        inc     dptr
        mov     a,#0xa0
l_3f96:
        movx    @dptr,a
        mov     dptr,#tick
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     a,r3
        add     a,acc
        add     a,acc
        add     a,#<0x0bc2
        mov     dpl,a
        clr     a
        addc    a,#>0x0bc2
        mov     dph,a
        lcall   c51_lstxdata
l_3fb6:
        mov     dptr,#0x04fc
        movx    a,@dptr
        mov     r7,a
        ret

; EDIDを受信ポートのEDID用メモリーに書く。
        .org    0x3fbc
edid_write:
        mov     dptr,#0x04ff
        mov     a,r7
        movx    @dptr,a
        inc     dptr
        mov     a,r3
        movx    @dptr,a
        inc     dptr
        mov     a,r2
        movx    @dptr,a
        inc     dptr
        mov     a,r1
        movx    @dptr,a
        clr     a
        inc     dptr
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        mov     a,#0xc0
        add     a,r5
        mov     dpl,a
        clr     a
        addc    a,#0x04
        mov     dph,a
        movx    a,@dptr
        inc     a
        mov     dptr,#0x0505
        movx    @dptr,a
        mov     r3,#0xff
        mov     r2,#>s_a159
        mov     r1,#<s_a159             ; "EdidBlock=%bx"
        mov     dptr,#0x0721
        movx    @dptr,a
        lcall   printf
        mov     dptr,#0x04ff
        movx    a,@dptr
        mov     r7,a
        lcall   f_cdff
        mov     dptr,#0x04ff
        movx    a,@dptr
        dec     a
        jnz     l_4000
        ljmp    l_4083
l_4000:
        dec     a
        jnz     l_4006
        ljmp    l_40f3
l_4006:
        dec     a
        jnz     l_400c
        ljmp    l_4162
l_400c:
        add     a,#0x03
        jz      l_4013
        ljmp    l_41d7
l_4013:
        mov     dptr,#0xf044
        movx    a,@dptr
        orl     a,#0x07
        movx    @dptr,a
        mov     dptr,#0xf04e
        movx    a,@dptr
        orl     a,#0x10
        mov     r7,a
        movx    @dptr,a
        clr     a
        mov     dptr,#0xf043
        movx    @dptr,a
        mov     a,r7
        anl     a,#0xef
        mov     dptr,#0xf04e
        movx    @dptr,a
        mov     dptr,#0xf045
        movx    a,@dptr
        anl     a,#0x7f
        movx    @dptr,a
        clr     a
        mov     dptr,#0x0503
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
l_403c:
        mov     dptr,#0x0505
        movx    a,@dptr
        mov     b,#0x80
        mul     ab
        mov     r7,a
        mov     dptr,#0x0503
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        clr     c
        subb    a,r7
        mov     a,r4
        subb    a,b
        jnc     l_407a
        mov     dptr,#0x0500
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dpl,r5
        mov     dph,r4
        lcall   c51_cldoptr
        mov     dptr,#0xf094
        movx    @dptr,a
        mov     dptr,#0x0504
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        jnz     l_403c
        mov     dptr,#0x0503
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        sjmp    l_403c
l_407a:
        mov     dptr,#0xf045
        movx    a,@dptr
        orl     a,#0x80
        ljmp    l_41cf
l_4083:
        mov     dptr,#0xf044
        movx    a,@dptr
        orl     a,#0x0b
        movx    @dptr,a
        mov     dptr,#0xf04e
        movx    a,@dptr
        orl     a,#0x10
        mov     r7,a
        movx    @dptr,a
        clr     a
        mov     dptr,#0xf043
        movx    @dptr,a
        mov     a,r7
        anl     a,#0xef
        mov     dptr,#0xf04e
        movx    @dptr,a
        mov     dptr,#0xf045
        movx    a,@dptr
        anl     a,#0xbf
        movx    @dptr,a
        clr     a
        mov     dptr,#0x0503
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
l_40ac:
        mov     dptr,#0x0505
        movx    a,@dptr
        mov     b,#0x80
        mul     ab
        mov     r7,a
        mov     dptr,#0x0503
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        clr     c
        subb    a,r7
        mov     a,r4
        subb    a,b
        jnc     l_40ea
        mov     dptr,#0x0500
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dpl,r5
        mov     dph,r4
        lcall   c51_cldoptr
        mov     dptr,#0xf094
        movx    @dptr,a
        mov     dptr,#0x0504
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        jnz     l_40ac
        mov     dptr,#0x0503
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        sjmp    l_40ac
l_40ea:
        mov     dptr,#0xf045
        movx    a,@dptr
        orl     a,#0x40
        ljmp    l_41cf
l_40f3:
        mov     dptr,#0xf044
        movx    a,@dptr
        orl     a,#0x13
        movx    @dptr,a
        mov     dptr,#0xf04e
        movx    a,@dptr
        orl     a,#0x10
        mov     r7,a
        movx    @dptr,a
        clr     a
        mov     dptr,#0xf043
        movx    @dptr,a
        mov     a,r7
        anl     a,#0xef
        mov     dptr,#0xf04e
        movx    @dptr,a
        mov     dptr,#0xf045
        movx    a,@dptr
        anl     a,#0xdf
        movx    @dptr,a
        clr     a
        mov     dptr,#0x0503
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
l_411c:
        mov     dptr,#0x0505
        movx    a,@dptr
        mov     b,#0x80
        mul     ab
        mov     r7,a
        mov     dptr,#0x0503
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        clr     c
        subb    a,r7
        mov     a,r4
        subb    a,b
        jnc     l_415a
        mov     dptr,#0x0500
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dpl,r5
        mov     dph,r4
        lcall   c51_cldoptr
        mov     dptr,#0xf094
        movx    @dptr,a
        mov     dptr,#0x0504
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        jnz     l_411c
        mov     dptr,#0x0503
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        sjmp    l_411c
l_415a:
        mov     dptr,#0xf045
        movx    a,@dptr
        orl     a,#0x20
        sjmp    l_41cf
l_4162:
        mov     dptr,#0xf044
        movx    a,@dptr
        orl     a,#0x23
        movx    @dptr,a
        mov     dptr,#0xf04e
        movx    a,@dptr
        orl     a,#0x10
        mov     r7,a
        movx    @dptr,a
        clr     a
        mov     dptr,#0xf043
        movx    @dptr,a
        mov     a,r7
        anl     a,#0xef
        mov     dptr,#0xf04e
        movx    @dptr,a
        mov     dptr,#0xf045
        movx    a,@dptr
        anl     a,#0xef
        movx    @dptr,a
        clr     a
        mov     dptr,#0x0503
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
l_418b:
        mov     dptr,#0x0505
        movx    a,@dptr
        mov     b,#0x80
        mul     ab
        mov     r7,a
        mov     dptr,#0x0503
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        clr     c
        subb    a,r7
        mov     a,r4
        subb    a,b
        jnc     l_41c9
        mov     dptr,#0x0500
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dpl,r5
        mov     dph,r4
        lcall   c51_cldoptr
        mov     dptr,#0xf094
        movx    @dptr,a
        mov     dptr,#0x0504
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        jnz     l_418b
        mov     dptr,#0x0503
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        sjmp    l_418b
l_41c9:
        mov     dptr,#0xf045
        movx    a,@dptr
        orl     a,#0x10
l_41cf:
        movx    @dptr,a
        mov     dptr,#0xf044
        movx    a,@dptr
        anl     a,#0xfe
        movx    @dptr,a
l_41d7:
        ret

        .org    0x41d8
t_41d8:
        .db     0x41,0x0b,0xfa,0xff,0x41,0x0b,0xfb,0xff,0x41,0x0b,0xe5,0x00,0x44,0x0b,0xe6,0x00
        .db     0x00,0x00,0x00,0x44,0x0b,0xef,0x00,0x00,0x00,0x00,0x44,0x0b,0xbe,0x00,0x04,0x00
        .db     0x04,0x48,0x0b,0xc2,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x42,0x0b,0xca,0x00
        .db     0x00,0x42,0x0b,0xcc,0xff,0xff,0x42,0x0b,0xce,0xff,0xff,0x42,0x0b,0xd0,0x00,0x00
        .db     0x42,0x0b,0xd2,0x00,0x00,0x41,0x0b,0xb6,0x00,0x41,0x0b,0xbd,0x00,0x41,0x0b,0xb8
        .db     0x00,0x44,0x0b,0xb9,0x00,0x00,0x00,0x00,0x41,0x0b,0xb7,0x00,0x41,0x0b,0xb5,0x00
        .db     0x41,0x0b,0xa2,0x00,0x41,0x0b,0xa7,0x00,0x44,0x0b,0xa8,0x00,0x00,0x00,0x00,0x41
        .db     0x0b,0xac,0x00,0x44,0x0b,0xad,0x00,0x00,0x00,0x00,0x41,0x0b,0xf3,0xff,0x41,0x0b
        .db     0xf4,0x01,0x41,0x0b,0xf5,0x01,0x41,0x0b,0xf6,0x00,0x41,0x0b,0xea,0x00,0x42,0x0b
        .db     0xed,0x00,0x00,0x42,0x0a,0xf9,0x00,0x00,0x42,0x0a,0xfb,0x00,0x00,0x41,0x0a,0xfd
        .db     0xff,0x41,0x0a,0xfe,0xff,0x41,0x0a,0xff,0x00,0x41,0x0b,0x00,0x03,0x48,0x0b,0x01
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x50,0x0b,0x09,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x44,0x0b,0x19,0x00,0x00
        .db     0x00,0x00,0x44,0x0b,0x1d,0x00,0x00,0x00,0x00,0x48,0x0b,0x21,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x50,0x0b,0x29,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x44,0x0b,0x39,0x00,0x00,0x00,0x00,0x41,0x0b
        .db     0x3d,0x01,0x48,0x0b,0x3e,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x42,0x0b,0x46
        .db     0xff,0xff,0x42,0x0b,0x48,0xff,0xff,0x48,0x0b,0x4a,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x42,0x0b,0x52,0xff,0xff,0x42,0x0b,0x54,0xff,0xff,0x42,0x0b,0x56,0xff
        .db     0xff,0x44,0x0b,0x58,0x00,0x00,0x00,0x00,0x48,0x0b,0x5c,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x42,0x0b,0x64,0x00,0x00,0x44,0x0b,0x66,0x00,0x00,0x00,0x00,0x48
        .db     0x0b,0x6a,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x42,0x0b,0x72,0x00,0x00,0x42
        .db     0x0b,0x74,0x00,0x00,0x44,0x0b,0x76,0x00,0x00,0x00,0x00,0x48,0x0b,0x7a,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x42,0x0b,0x82,0x00,0x00,0x41,0x0b,0x84,0x01,0x42
        .db     0x0a,0xf7,0x00,0x00,0x48,0x0a,0xcc,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x41
        .db     0x0a,0xb8,0x05,0x41,0x0a,0xb7,0x50,0x41,0x0a,0xb9,0x00,0x41,0x0a,0xb6,0x05,0x41
        .db     0x0a,0xaa,0x00,0x41,0x0a,0xab,0x00,0x41,0x0a,0xac,0x00,0x44,0x0a,0xad,0x00,0x00
        .db     0x00,0x00,0x41,0x0a,0xb1,0x10,0x44,0x0a,0xb2,0x00,0x00,0x00,0x00,0x41,0x0b,0xd4
        .db     0xee,0x42,0x0b,0xd5,0x11,0x00,0x41,0x0b,0x85,0x00,0x44,0x0b,0x86,0x00,0x00,0x00
        .db     0x00,0x41,0x0b,0x8a,0x00,0x44,0x0b,0x8b,0x00,0x00,0x00,0x00,0x44,0x0b,0x8f,0x00
        .db     0x00,0x00,0x00,0x41,0x0b,0x93,0x00,0x44,0x0b,0x94,0x00,0x00,0x00,0x00,0x41,0x0b
        .db     0x98,0x00,0x44,0x0b,0x99,0x00,0x00,0x00,0x00,0x41,0x0b,0x9d,0x00,0x44,0x0b,0x9e
        .db     0x00,0x00,0x00,0x00,0x42,0x0b,0xfc,0xff,0xff,0x41,0x0b,0xff,0xff,0x41,0x0b,0xfe
        .db     0xff,0x00

        .org    0x43ea
f_43ea:
        mov     dptr,#0x0512
        mov     a,r7
        movx    @dptr,a
        inc     dptr
        mov     a,r4
        movx    @dptr,a
        inc     dptr
        mov     a,r5
        movx    @dptr,a
        clr     a
        mov     dptr,#0x0518
        movx    @dptr,a
l_43fa:
        mov     dptr,#0x0518
        movx    a,@dptr
        mov     r5,a
        clr     c
        subb    a,#0x04
        jc      l_4407
        ljmp    l_45f7
l_4407:
        mov     dptr,#0x053b
        mov     a,#0x01
        movx    @dptr,a
        inc     dptr
        mov     a,#0x05
        movx    @dptr,a
        inc     dptr
        mov     a,#0x17
        movx    @dptr,a
        mov     r2,#0x05
        mov     r1,#0x16
        lcall   f_8464
        mov     dptr,#0x0516
        movx    a,@dptr
        xrl     a,#0x01
        jz      l_4427
        ljmp    l_45ee
l_4427:
        inc     dptr
        movx    a,@dptr
        xrl     a,#0xfd
        jz      l_4430
        ljmp    l_45ee
l_4430:
        inc     dptr
        movx    a,@dptr
        mov     b,#0x12
        mul     ab
        add     a,#0xe0
        mov     r1,a
        mov     a,#0x08
        addc    a,b
        mov     r2,a
        inc     dptr
        mov     a,#0x01
        movx    @dptr,a
        inc     dptr
        mov     a,r2
        movx    @dptr,a
        inc     dptr
        mov     a,r1
        movx    @dptr,a
        mov     dptr,#0x0513
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        setb    c
        subb    a,#0xff
        mov     a,r6
        subb    a,#0x00
        jc      l_445e
        mov     a,r7
        inc     a
        inc     dptr
        movx    @dptr,a
        sjmp    l_4465
l_445e:
        mov     dptr,#0x0513
        inc     dptr
        movx    a,@dptr
        inc     dptr
        movx    @dptr,a
l_4465:
        mov     dptr,#0x0519
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        add     a,#0x04
        mov     r1,a
        clr     a
        addc    a,r2
        mov     r2,a
        lcall   c51_cldptr
        anl     a,#0x0f
        lcall   f_0ce3
        mov     dptr,#0x0512
        movx    a,@dptr
        dec     a
        jz      l_44ec
        dec     a
        jnz     l_448a
        ljmp    l_453b
l_448a:
        dec     a
        jnz     l_4490
        ljmp    l_4589
l_4490:
        dec     a
        jnz     l_4496
        ljmp    l_45d7
l_4496:
        add     a,#0x04
        jz      l_449d
        ljmp    l_45ee
l_449d:
        setb    c
        mov     dptr,#0x0514
        movx    a,@dptr
        subb    a,#0xff
        mov     dptr,#0x0513
        movx    a,@dptr
        subb    a,#0x00
        mov     dptr,#0x0519
        movx    a,@dptr
        mov     r3,a
        jc      l_44c3
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        add     a,#0x04
        mov     r1,a
        clr     a
        addc    a,r2
        mov     r2,a
        lcall   c51_cldptr
        orl     a,#0x01
        sjmp    l_44d3
l_44c3:
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        add     a,#0x04
        mov     r1,a
        clr     a
        addc    a,r2
        mov     r2,a
        lcall   c51_cldptr
        anl     a,#0xfe
l_44d3:
        lcall   f_0ce3
        mov     dptr,#0x0515
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0519
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x0005
        ljmp    l_45ea
l_44ec:
        setb    c
        mov     dptr,#0x0514
        movx    a,@dptr
        subb    a,#0xff
        mov     dptr,#0x0513
        movx    a,@dptr
        subb    a,#0x00
        mov     dptr,#0x0519
        movx    a,@dptr
        mov     r3,a
        jc      l_4512
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        add     a,#0x04
        mov     r1,a
        clr     a
        addc    a,r2
        mov     r2,a
        lcall   c51_cldptr
        orl     a,#0x02
        sjmp    l_4522
l_4512:
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        add     a,#0x04
        mov     r1,a
        clr     a
        addc    a,r2
        mov     r2,a
        lcall   c51_cldptr
        anl     a,#0xfd
l_4522:
        lcall   f_0ce3
        mov     dptr,#0x0515
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0519
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x0006
        ljmp    l_45ea
l_453b:
        setb    c
        mov     dptr,#0x0514
        movx    a,@dptr
        subb    a,#0xff
        mov     dptr,#0x0513
        movx    a,@dptr
        subb    a,#0x00
        mov     dptr,#0x0519
        movx    a,@dptr
        mov     r3,a
        jc      l_4561
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        add     a,#0x04
        mov     r1,a
        clr     a
        addc    a,r2
        mov     r2,a
        lcall   c51_cldptr
        orl     a,#0x04
        sjmp    l_4571
l_4561:
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        add     a,#0x04
        mov     r1,a
        clr     a
        addc    a,r2
        mov     r2,a
        lcall   c51_cldptr
        anl     a,#0xfb
l_4571:
        lcall   f_0ce3
        mov     dptr,#0x0515
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0519
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x0007
        sjmp    l_45ea
l_4589:
        setb    c
        mov     dptr,#0x0514
        movx    a,@dptr
        subb    a,#0xff
        mov     dptr,#0x0513
        movx    a,@dptr
        subb    a,#0x00
        mov     dptr,#0x0519
        movx    a,@dptr
        mov     r3,a
        jc      l_45af
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        add     a,#0x04
        mov     r1,a
        clr     a
        addc    a,r2
        mov     r2,a
        lcall   c51_cldptr
        orl     a,#0x08
        sjmp    l_45bf
l_45af:
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        add     a,#0x04
        mov     r1,a
        clr     a
        addc    a,r2
        mov     r2,a
        lcall   c51_cldptr
        anl     a,#0xf7
l_45bf:
        lcall   f_0ce3
        mov     dptr,#0x0515
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0519
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x0008
        sjmp    l_45ea
l_45d7:
        mov     dptr,#0x0515
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0519
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x0009
l_45ea:
        mov     a,r7
        lcall   c51_cstoptr
l_45ee:
        mov     dptr,#0x0518
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        ljmp    l_43fa
l_45f7:
        ret

        .org    0x45f8
t_45f8:
        .db     0x0d,0x0a
        .ascii  "Arc Mode=%bx"
        .db     0x00
s_4607:
        .db     0x0d,0x0a
        .ascii  "CEC_PhyAddr[0]=%bx"
        .db     0x00
s_461c:
        .db     0x0d,0x0a
        .ascii  "CEC_PhyAddr[1]=%bx"
        .db     0x00
s_4631:
        .db     0x0d,0x0a
        .ascii  "CEC_TX: "
        .db     0x00
s_463c:
        .ascii  "%.2bx "
        .db     0x00
s_4643:
        .db     0x0d,0x0a
        .ascii  "CEC_RX: "
        .db     0x00
s_464e:
        .db     0x0d,0x0a
        .ascii  " CEC SEND DATA OVER TIME"
        .db     0x00
        .db     0x0d,0x0a
        .ascii  " __70__AUDIO_MODE_REQUEST: SET_AUDIO_MODE_OFF"
        .db     0x00
        .db     0x0d,0x0a
        .ascii  " __70__AUDIO_MODE_REQUEST: SET_AUDIO_MODE_ON"
        .db     0x00
        .db     0x0d,0x0a
        .ascii  " __C1__Report ARC Terminated:   NO Parse"
        .db     0x00
        .db     0x0d,0x0a
        .ascii  " __C2__Report ARC Terminated:   NO Parse"
        .db     0x00
        .db     0x0d,0x0a
        .ascii  " __C3__ Request ARC Initiation :INITIATE_ARC "
        .db     0x00
        .db     0x0d,0x0a
        .ascii  " __C4__ Request ARC Termination: INITIATE_ARC"
        .db     0x00
        .db     0x0d,0x0a
        .ascii  " Arc_Send_Set(ON) :KEY"
        .db     0x00
        .db     0x0d,0x0a
        .ascii  " Arc_Send_Set(OFF) :KEY"
        .db     0x00
        .db     0x0d,0x0a
        .ascii  "  ARC_SW_Set else case"
        .db     0x00
        .db     0xc0,0xc5,0x47,0x41,0x75,0x64,0x69,0x6f,0x20,0x53,0x79,0x73,0x74,0x65,0x6d,0x87
        .db     0x4c,0x54,0x4d,0x90,0x00
t_47df:
        .db     0x72,0x01
s_47e1:
        .db     0x72,0x00,0x7a,0x7f,0x7e,0x01,0x7e,0x00,0x9e,0x05,0xa3,0x09,0x07,0x07

        .org    0x47ef
f_47ef:
        mov     dptr,#0x050c
        mov     a,#0x12
        movx    @dptr,a
        mov     r0,#0x0e
        mov     r4,#0x05
        mov     r5,#0x01
        mov     r3,#0xff
        mov     r2,#>t_ad18
        mov     r1,#<t_ad18
        mov     r6,#0x00
        mov     r7,#0x02
        lcall   c51_copy
        mov     r0,#0x10
        mov     r4,#0x05
        mov     r5,#0x01
        mov     r3,#0xff
        mov     r2,#>t_ad1a
        mov     r1,#<t_ad1a
        mov     r6,#0x00
        mov     r7,#0x02
        lcall   c51_copy
        mov     r0,#0x12
        mov     r4,#0x05
        mov     r5,#0x01
        mov     r3,#0xff
        mov     r2,#>t_ad1c
        mov     r1,#<t_ad1c
        mov     r6,#0x00
        mov     r7,#0x04
        lcall   c51_copy
        mov     r0,#0x16
        mov     r4,#0x05
        mov     r5,#0x01
        mov     r3,#0xff
        mov     r2,#>t_ad20
        mov     r1,#<t_ad20
        mov     r6,#0x00
        mov     r7,#0x04
        lcall   c51_copy
        mov     r0,#0x1a
        mov     r4,#0x05
        mov     r5,#0x01
        mov     r3,#0xff
        mov     r2,#>t_ad24
        mov     r1,#<t_ad24
        mov     r6,#0x00
        mov     r7,#0x04
        lcall   c51_copy
        mov     r0,#0x1e
        mov     r4,#0x05
        mov     r5,#0x01
        mov     r3,#0xff
        mov     r2,#>t_ad28
        mov     r1,#<t_ad28
        mov     r6,#0x00
        mov     r7,#0x04
        lcall   c51_copy
        clr     a
        mov     r7,a
        lcall   f_34c2
        mov     r7,#0x01
        lcall   f_34c2
        mov     dptr,#0x074c
        movx    a,@dptr
        mov     r7,a
        clr     c
        subb    a,#0x7e
        jnc     l_487d
        sjmp    l_487f
l_487d:
        mov     r7,#0x7e
l_487f:
        mov     dptr,#0x050e
        mov     a,r7
        movx    @dptr,a
        clr     c
        mov     a,#0x7e
        subb    a,r7
        mov     r7,a
        clr     a
        subb    a,#0x00
        mov     r6,a
        mov     dptr,#0x050c
        movx    a,@dptr
        mov     r3,a
        mov     r2,#0x00
        mov     r5,a
        mov     r4,#0x00
        lcall   c51_uidiv
        mov     dptr,#0x0510
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0x07cc
        movx    a,@dptr
        mov     r7,a
        clr     c
        subb    a,#0x7e
        jnc     l_48ab
        sjmp    l_48ad
l_48ab:
        mov     r7,#0x7e
l_48ad:
        mov     dptr,#0x050f
        mov     a,r7
        movx    @dptr,a
        clr     c
        mov     a,#0x7e
        subb    a,r7
        mov     r7,a
        clr     a
        subb    a,#0x00
        mov     r6,a
        mov     r5,ar3
        mov     r4,ar2
        lcall   c51_uidiv
        mov     dptr,#0x0511
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0x0510
        movx    a,@dptr
        mov     r6,a
        clr     c
        subb    a,r7
        jnc     l_48d4
        mov     r7,ar6
        sjmp    l_48d9
l_48d4:
        mov     dptr,#0x0511
        movx    a,@dptr
        mov     r7,a
l_48d9:
        mov     dptr,#0x050d
        mov     a,r7
        movx    @dptr,a
        clr     a
        mov     dptr,#0x050b
        movx    @dptr,a
l_48e3:
        mov     dptr,#0x050d
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x050b
        movx    a,@dptr
        mov     r6,a
        clr     c
        subb    a,r7
        jc      l_48f4
        ljmp    l_49b7
l_48f4:
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     a,r6
        mov     b,r7
        mul     ab
        mov     r7,a
        mov     dptr,#0x050e
        movx    a,@dptr
        add     a,r7
        add     a,#0x4a
        mov     r1,a
        clr     a
        addc    a,#0x07
        mov     r2,a
        mov     r3,#0x01
        push    ar3
        mov     dptr,#0x0542
        mov     a,r3
        movx    @dptr,a
        inc     dptr
        mov     a,#0x05
        movx    @dptr,a
        inc     dptr
        mov     a,#0x12
        movx    @dptr,a
        pop     ar3
        mov     r7,#0x01
        lcall   f_20f6
        mov     dptr,#0x050c
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x050b
        movx    a,@dptr
        mov     b,r7
        mul     ab
        mov     r7,a
        mov     dptr,#0x050f
        movx    a,@dptr
        add     a,r7
        add     a,#0xca
        mov     r1,a
        clr     a
        addc    a,#0x07
        mov     r2,a
        mov     r3,#0x01
        push    ar3
        mov     dptr,#0x0542
        mov     a,r3
        movx    @dptr,a
        inc     dptr
        mov     a,#0x05
        movx    @dptr,a
        inc     dptr
        mov     a,#0x14
        movx    @dptr,a
        pop     ar3
        mov     r7,#0x01
        lcall   f_20f6
        mov     dptr,#0x0514
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        setb    c
        mov     dptr,#0x0513
        movx    a,@dptr
        subb    a,r7
        mov     dptr,#0x0512
        movx    a,@dptr
        subb    a,r6
        jc      l_49ae
        mov     dptr,#0x050c
        movx    a,@dptr
        mov     r7,a
        mov     r5,a
        mov     r4,#0x00
        mov     r6,ar4
        push    ar5
        mov     dptr,#0x050b
        movx    a,@dptr
        mov     b,r7
        mul     ab
        mov     r7,a
        mov     dptr,#0x050f
        movx    a,@dptr
        add     a,r7
        add     a,#0xca
        mov     r1,a
        clr     a
        addc    a,#0x07
        mov     r2,a
        mov     r3,#0x01
        push    ar1
        mov     dptr,#0x050c
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x050b
        movx    a,@dptr
        mov     b,r7
        mul     ab
        mov     r7,a
        mov     dptr,#0x050e
        movx    a,@dptr
        add     a,r7
        add     a,#0x4a
        mov     r1,a
        clr     a
        addc    a,#0x07
        mov     r0,ar1
        mov     r4,a
        mov     r5,#0x01
        pop     ar1
        pop     ar7
        lcall   c51_copy
l_49ae:
        mov     dptr,#0x050b
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        ljmp    l_48e3
l_49b7:
        mov     dptr,#0x050c
        movx    a,@dptr
        mov     r7,a
        inc     dptr
        movx    a,@dptr
        mov     b,r7
        mul     ab
        mov     r7,a
        inc     dptr
        movx    a,@dptr
        add     a,r7
        movx    @dptr,a
l_49c6:
        mov     dptr,#0x050e
        movx    a,@dptr
        mov     r7,a
        clr     c
        subb    a,#0x7e
        jnc     l_49e4
        mov     a,#0x4a
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#0x07
        mov     dph,a
        clr     a
        movx    @dptr,a
        mov     dptr,#0x050e
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        sjmp    l_49c6
l_49e4:
        ret

        .org    0x49e5
f_49e5:
        mov     dptr,#0x050c
        lcall   f_a479
        clr     a
        mov     dptr,#0x050e
        movx    @dptr,a
l_49f0:
        mov     dptr,#0x084a
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x050e
        movx    a,@dptr
        mov     r6,a
        clr     c
        subb    a,r7
        jc      l_4a01
        ljmp    l_4bcf
l_4a01:
        mov     a,#0x4b
        add     a,r6
        mov     dpl,a
        clr     a
        addc    a,#0x08
        mov     dph,a
        movx    a,@dptr
        xrl     a,#0x07
        jz      l_4a13
        ljmp    l_4bc6
l_4a13:
        mov     dptr,#0x050e
        movx    a,@dptr
        add     a,#<0x085a
        mov     dpl,a
        clr     a
        addc    a,#>0x085a
        mov     dph,a
        movx    a,@dptr
        mov     dptr,#0x0511
        movx    @dptr,a
        add     a,#<0x074a
        mov     dpl,a
        clr     a
        addc    a,#>0x074a
        mov     dph,a
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x050f
        movx    @dptr,a
        mov     dptr,#0x050c
        movx    a,@dptr
        mov     r6,a
        mov     a,r7
        xrl     a,r6
        jz      l_4a40
        ljmp    l_4bc6
l_4a40:
        mov     r7,a
        mov     r6,a
l_4a42:
        mov     dptr,#0x0878
        movx    a,@dptr
        mov     r5,a
        mov     a,r6
        clr     c
        subb    a,r5
        jc      l_4a4f
        ljmp    l_4afb
l_4a4f:
        mov     a,#0x79
        add     a,r6
        mov     dpl,a
        clr     a
        addc    a,#0x08
        mov     dph,a
        movx    a,@dptr
        xrl     a,#0x07
        jz      l_4a61
        ljmp    l_4af7
l_4a61:
        mov     a,#0x88
        add     a,r6
        mov     dpl,a
        clr     a
        addc    a,#0x08
        mov     dph,a
        movx    a,@dptr
        mov     dptr,#0x0512
        movx    @dptr,a
        add     a,#<0x07ca
        mov     dpl,a
        clr     a
        addc    a,#>0x07ca
        mov     dph,a
        movx    a,@dptr
        mov     r5,a
        mov     dptr,#0x0510
        movx    @dptr,a
        mov     dptr,#0x050f
        movx    a,@dptr
        xrl     a,r5
        jnz     l_4af7
        mov     r7,#0x01
        mov     a,#0x97
        add     a,r6
        mov     dpl,a
        clr     a
        addc    a,#0x08
        mov     dph,a
        movx    a,@dptr
        mov     r5,a
        mov     dptr,#0x050e
        movx    a,@dptr
        add     a,#<0x0869
        mov     dpl,a
        clr     a
        addc    a,#>0x0869
        mov     dph,a
        movx    a,@dptr
        mov     r4,a
        clr     c
        subb    a,r5
        jnc     l_4aab
        mov     r5,ar4
        sjmp    l_4aab
l_4aab:
        mov     dptr,#0x0514
        mov     a,r5
        movx    @dptr,a
        clr     a
        mov     dptr,#0x0513
        movx    @dptr,a
l_4ab5:
        mov     dptr,#0x0514
        movx    a,@dptr
        mov     r5,a
        mov     dptr,#0x0513
        movx    a,@dptr
        clr     c
        subb    a,r5
        jnc     l_4ac7
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        sjmp    l_4ab5
l_4ac7:
        mov     dptr,#0x050e
        movx    a,@dptr
        add     a,#<0x0869
        mov     dpl,a
        clr     a
        addc    a,#>0x0869
        mov     dph,a
        movx    a,@dptr
        mov     r5,a
        mov     dptr,#0x0513
        movx    a,@dptr
        mov     r4,a
        clr     c
        subb    a,r5
        jnc     l_4af7
        mov     dptr,#0x0511
        movx    a,@dptr
        add     a,r4
        add     a,#<0x074a
        mov     dpl,a
        clr     a
        addc    a,#>0x074a
        mov     dph,a
        clr     a
        movx    @dptr,a
        mov     dptr,#0x0513
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        sjmp    l_4ac7
l_4af7:
        inc     r6
        ljmp    l_4a42
l_4afb:
        mov     a,r7
        jz      l_4b01
        ljmp    l_4bc6
l_4b01:
        mov     dptr,#0x050d
        movx    a,@dptr
        jnz     l_4b41
        inc     dptr
        movx    a,@dptr
        add     a,#<0x0869
        mov     dpl,a
        clr     a
        addc    a,#>0x0869
        mov     dph,a
        movx    a,@dptr
        mov     r7,a
        mov     r6,#0x00
        mov     r5,#0x00
        mov     dptr,#0x0511
        movx    a,@dptr
        add     a,#0x4a
        mov     r1,a
        clr     a
        addc    a,#0x07
        mov     r2,a
        mov     r3,#0x01
        lcall   c51_memset
        mov     r6,#0x00
        mov     r7,#0x01
        mov     r5,#0x21
        mov     dptr,#0x0511
        movx    a,@dptr
        add     a,#0x4a
        mov     r1,a
        clr     a
        addc    a,#0x07
        mov     r2,a
        mov     r3,#0x01
        lcall   c51_memset
        ljmp    l_4bc6
l_4b41:
        mov     dptr,#0x050e
        movx    a,@dptr
        add     a,#<0x0869
        mov     dpl,a
        clr     a
        addc    a,#>0x0869
        mov     dph,a
        movx    a,@dptr
        inc     a
        mov     dptr,#0x0514
        movx    @dptr,a
        mov     dptr,#0x0511
        movx    a,@dptr
        dec     a
        mov     dptr,#0x0513
        movx    @dptr,a
l_4b5d:
        mov     dptr,#0x0514
        movx    a,@dptr
        mov     r7,a
        clr     c
        mov     a,#0x7f
        subb    a,r7
        mov     r6,a
        mov     dptr,#0x0513
        movx    a,@dptr
        mov     r5,a
        setb    c
        subb    a,r6
        jnc     l_4b91
        mov     a,r5
        add     a,r7
        add     a,#<0x074a
        mov     dpl,a
        clr     a
        addc    a,#>0x074a
        mov     dph,a
        movx    a,@dptr
        mov     r7,a
        mov     a,#0x4a
        add     a,r5
        mov     dpl,a
        clr     a
        addc    a,#0x07
        mov     dph,a
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0x0513
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        sjmp    l_4b5d
l_4b91:
        mov     dptr,#0x0513
        mov     a,#0x7f
        movx    @dptr,a
l_4b97:
        mov     dptr,#0x0514
        movx    a,@dptr
        mov     r7,a
        clr     c
        mov     a,#0x7f
        subb    a,r7
        mov     r6,a
        mov     dptr,#0x0513
        movx    a,@dptr
        mov     r5,a
        setb    c
        subb    a,r6
        jc      l_4bbe
        mov     a,#0x4a
        add     a,r5
        mov     dpl,a
        clr     a
        addc    a,#0x07
        mov     dph,a
        clr     a
        movx    @dptr,a
        mov     dptr,#0x0513
        movx    a,@dptr
        dec     a
        movx    @dptr,a
        sjmp    l_4b97
l_4bbe:
        mov     dptr,#0x074c
        movx    a,@dptr
        clr     c
        subb    a,r7
        movx    @dptr,a
        ret
l_4bc6:
        mov     dptr,#0x050e
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        ljmp    l_49f0
l_4bcf:
        ret

; モニターの接続(HPDと終端)を調べる。
        .org    0x4bd0
tx_check_monitor:
        mov     dptr,#0x04ee
        mov     a,r7
        movx    @dptr,a
        inc     dptr
        mov     a,r3
        movx    @dptr,a
        inc     dptr
        mov     a,r2
        movx    @dptr,a
        inc     dptr
        mov     a,r1
        movx    @dptr,a
        clr     a
        inc     dptr
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        mov     dptr,#0x04ee
        movx    a,@dptr
        mov     r7,a
        add     a,#<0x0b46
        mov     dpl,a
        clr     a
        addc    a,#>0x0b46
        mov     dph,a
        movx    a,@dptr
        cpl     a
        jz      l_4c03
        mov     a,#0x48
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#0x0b
        mov     dph,a
        movx    a,@dptr
        cjne    a,#0xff,l_4c30
l_4c03:
        mov     dptr,#0x04ee
        movx    a,@dptr
        mov     r7,a
        lcall   tx_has_hpd
        mov     r6,ar7
        mov     dptr,#0x04ee
        movx    a,@dptr
        mov     r7,a
        add     a,#<0x0b46
        mov     dpl,a
        clr     a
        addc    a,#>0x0b46
        mov     dph,a
        mov     a,r6
        movx    @dptr,a
        lcall   tx_has_termination
        mov     dptr,#0x04ee
        movx    a,@dptr
        add     a,#<0x0b48
        mov     dpl,a
        clr     a
        addc    a,#>0x0b48
        mov     dph,a
        mov     a,r7
        movx    @dptr,a
        ret
l_4c30:
        mov     dptr,#0x04ef
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x04ee
        movx    a,@dptr
        mov     dpl,a
        mov     dph,#0x00
        lcall   c51_cldoptr
        mov     r7,a
        xrl     a,#0x02
        jnz     l_4c4f
        ljmp    l_4da2
l_4c4f:
        mov     a,r7
        xrl     a,#0x01
        jnz     l_4c57
        ljmp    l_4da2
l_4c57:
        mov     dptr,#0x04ee
        movx    a,@dptr
        mov     r7,a
        lcall   tx_has_hpd
        mov     dptr,#0x04f2
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0x04ee
        movx    a,@dptr
        mov     r7,a
        lcall   tx_has_termination
        mov     dptr,#0x04f3
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0x04ee
        movx    a,@dptr
        mov     r7,a
        add     a,#<0x0b46
        mov     dpl,a
        clr     a
        addc    a,#>0x0b46
        mov     dph,a
        movx    a,@dptr
        mov     r6,a
        mov     dptr,#0x04f2
        movx    a,@dptr
        mov     r5,a
        cjne    a,ar6,l_4c9c
        mov     a,#0x48
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#0x0b
        mov     dph,a
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x04f3
        movx    a,@dptr
        xrl     a,r7
        jz      l_4ce8
l_4c9c:
        mov     dptr,#0x04f3
        movx    a,@dptr
        mov     r3,a
        cjne    a,ar5,l_4cc6
        mov     dptr,#tick
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x04ee
        movx    a,@dptr
        add     a,acc
        add     a,acc
        add     a,#<0x0b4a
        mov     dpl,a
        clr     a
        addc    a,#>0x0b4a
        mov     dph,a
        lcall   c51_lstxdata
l_4cc6:
        mov     dptr,#0x04f2
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x04ee
        movx    a,@dptr
        mov     r6,a
        add     a,#<0x0b46
        mov     dpl,a
        clr     a
        addc    a,#>0x0b46
        mov     dph,a
        mov     a,r7
        movx    @dptr,a
        mov     a,#0x48
        add     a,r6
        mov     dpl,a
        clr     a
        addc    a,#0x0b
        mov     dph,a
        mov     a,r3
        movx    @dptr,a
        ret
l_4ce8:
        mov     dptr,#0x04ee
        movx    a,@dptr
        mov     b,#0x04
        mul     ab
        add     a,#0x4a
        mov     r1,a
        mov     a,#0x0b
        addc    a,b
        mov     r2,a
        mov     r3,#0x01
        mov     r5,#0xc8
        mov     r4,#0x00
        lcall   elapsed
        mov     a,r7
        jnz     l_4d07
        ljmp    l_4da2
l_4d07:
        mov     dptr,#0x04ef
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x04ee
        movx    a,@dptr
        mov     dpl,a
        mov     dph,#0x00
        lcall   c51_cldoptr
        jnz     l_4d4a
        mov     dptr,#0x04f2
        movx    a,@dptr
        xrl     a,#0x01
        jnz     l_4da2
        inc     dptr
        movx    a,@dptr
        xrl     a,#0x01
        jnz     l_4da2
        mov     dptr,#0x04ef
        inc     dptr
        inc     dptr
        mov     dptr,#0x04ee
        movx    a,@dptr
        mov     r7,a
        mov     dpl,a
        mov     dph,#0x00
        mov     a,#0x01
        lcall   c51_cstoptr
        mov     r3,#0xff
        mov     r2,#>s_277e
        mov     r1,#<s_277e             ; "TX%bxHpdRsen ALL High"
        sjmp    l_4d9a
l_4d4a:
        mov     dptr,#0x04ef
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x04ee
        movx    a,@dptr
        mov     dpl,a
        mov     dph,#0x00
        lcall   c51_cldoptr
        mov     r7,a
        xrl     a,#0x03
        jz      l_4d70
        mov     a,r7
        xrl     a,#0x03
        jz      l_4d70
        mov     a,r7
        xrl     a,#0x04
        jnz     l_4da2
l_4d70:
        mov     dptr,#0x04f2
        movx    a,@dptr
        jnz     l_4da2
        inc     dptr
        movx    a,@dptr
        jnz     l_4da2
        mov     dptr,#0x04ef
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x04ee
        movx    a,@dptr
        mov     r7,a
        mov     dpl,a
        mov     dph,#0x00
        mov     a,#0x02
        lcall   c51_cstoptr
        mov     r3,#0xff
        mov     r2,#>s_2796
        mov     r1,#<s_2796             ; "TX%bxHpdRsen ALL Low"
l_4d9a:
        mov     dptr,#0x0721
        mov     a,r7
        movx    @dptr,a
        lcall   printf
l_4da2:
        ret

        .org    0x4da3
f_4da3:
        mov     dptr,#0x050d
        mov     a,r7
        movx    @dptr,a
        inc     dptr
        mov     a,r5
        movx    @dptr,a
        clr     a
        inc     dptr
        movx    @dptr,a
l_4dae:
        mov     dptr,#0x050d
        movx    a,@dptr
        mov     r7,a
        mov     b,#0x2e
        mul     ab
        add     a,#<0x084a
        mov     dpl,a
        clr     a
        addc    a,#>0x084a
        mov     dph,a
        movx    a,@dptr
        mov     r6,a
        mov     dptr,#0x050f
        movx    a,@dptr
        mov     r5,a
        clr     c
        subb    a,r6
        jc      l_4dce
        ljmp    l_4f6b
l_4dce:
        mov     a,r7
        mov     b,#0x2e
        mul     ab
        add     a,#<0x084b
        mov     dpl,a
        clr     a
        addc    a,#>0x084b
        mov     dph,a
        mov     a,dpl
        add     a,r5
        mov     dpl,a
        clr     a
        addc    a,dph
        mov     dph,a
        movx    a,@dptr
        xrl     a,#0x03
        jz      l_4dee
        ljmp    l_4f62
l_4dee:
        mov     dptr,#0x050f
        movx    a,@dptr
        mov     r6,a
        mov     dptr,#0x050d
        movx    a,@dptr
        mov     b,#0x2e
        mul     ab
        add     a,#<0x0869
        mov     dpl,a
        clr     a
        addc    a,#>0x0869
        mov     dph,a
        mov     a,dpl
        add     a,r6
        mov     dpl,a
        clr     a
        addc    a,dph
        mov     dph,a
        movx    a,@dptr
        clr     c
        subb    a,#0x06
        jnc     l_4e17
        ljmp    l_4f62
l_4e17:
        mov     dptr,#0x050d
        lcall   f_9896
        lcall   c51_lcase
        .db     >l_4e30,<l_4e30,0x00,0x03,0x0c,0x00
        .db     >l_4ef8,<l_4ef8,0x00,0xd8,0x5d,0xc4
        .db     0x00,0x00,>l_4f62,<l_4f62
l_4e30:
        mov     dptr,#0x050f
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x050d
        movx    a,@dptr
        mov     r6,a
        mov     b,#0x2e
        mul     ab
        add     a,#<0x085a
        mov     dpl,a
        clr     a
        addc    a,#>0x085a
        mov     dph,a
        mov     a,dpl
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,dph
        mov     dph,a
        movx    a,@dptr
        mov     r5,a
        mov     a,r6
        mov     b,#0x80
        mul     ab
        add     a,#<0x074f
        mov     dpl,a
        clr     a
        addc    a,#>0x074f
        mov     dph,a
        mov     a,dpl
        add     a,r5
        mov     dpl,a
        clr     a
        addc    a,dph
        mov     dph,a
        movx    a,@dptr
        mov     r5,a
        mov     dptr,#0x0510
        movx    @dptr,a
        mov     a,#0xa8
        add     a,r6
        mov     dpl,a
        clr     a
        addc    a,#0x08
        mov     dph,a
        movx    a,@dptr
        anl     a,r5
        movx    @dptr,a
        mov     dptr,#0x050d
        movx    a,@dptr
        mov     r6,a
        mov     b,#0x2e
        mul     ab
        add     a,#<0x085a
        mov     dpl,a
        clr     a
        addc    a,#>0x085a
        mov     dph,a
        mov     a,dpl
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,dph
        mov     dph,a
        movx    a,@dptr
        mov     r7,a
        mov     a,r6
        mov     b,#0x80
        mul     ab
        add     a,#<0x0750
        mov     dpl,a
        clr     a
        addc    a,#>0x0750
        mov     dph,a
        mov     a,dpl
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,dph
        mov     dph,a
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0510
        movx    @dptr,a
        mov     a,#0xa6
        add     a,r6
        mov     dpl,a
        clr     a
        addc    a,#0x08
        mov     dph,a
        movx    a,@dptr
        mov     r6,a
        mov     a,r7
        setb    c
        subb    a,r6
        jc      l_4ed2
        mov     dptr,#0x0510
        movx    a,@dptr
        mov     r7,a
        sjmp    l_4ed4
l_4ed2:
        mov     r7,ar6
l_4ed4:
        mov     dptr,#0x050d
        movx    a,@dptr
        mov     r6,a
        add     a,#<0x08a6
        mov     dpl,a
        clr     a
        addc    a,#>0x08a6
        mov     dph,a
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0x050e
        movx    a,@dptr
        jnz     l_4f62
        mov     a,#0xa8
        add     a,r6
        mov     dpl,a
        clr     a
        addc    a,#0x08
        mov     dph,a
        clr     a
        movx    @dptr,a
        sjmp    l_4f62
l_4ef8:
        mov     dptr,#0x050f
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x050d
        movx    a,@dptr
        mov     r6,a
        mov     b,#0x2e
        mul     ab
        add     a,#<0x085a
        mov     dpl,a
        clr     a
        addc    a,#>0x085a
        mov     dph,a
        mov     a,dpl
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,dph
        mov     dph,a
        movx    a,@dptr
        mov     r7,a
        mov     a,r6
        mov     b,#0x80
        mul     ab
        add     a,#<0x074e
        mov     dpl,a
        clr     a
        addc    a,#>0x074e
        mov     dph,a
        mov     a,dpl
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,dph
        mov     dph,a
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0510
        movx    @dptr,a
        mov     a,#0x48
        add     a,r6
        mov     dpl,a
        clr     a
        addc    a,#0x07
        mov     dph,a
        movx    a,@dptr
        mov     r6,a
        mov     a,r7
        setb    c
        subb    a,r6
        jc      l_4f51
        mov     dptr,#0x0510
        movx    a,@dptr
        mov     r7,a
        sjmp    l_4f53
l_4f51:
        mov     r7,ar6
l_4f53:
        mov     dptr,#0x050d
        movx    a,@dptr
        add     a,#<0x0748
        mov     dpl,a
        clr     a
        addc    a,#>0x0748
        mov     dph,a
        mov     a,r7
        movx    @dptr,a
l_4f62:
        mov     dptr,#0x050f
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        ljmp    l_4dae
l_4f6b:
        ret

        .org    0x4f6c
f_4f6c:
        mov     r3,#0x01
        mov     r2,#0x05
        mov     r1,#0x0b
        clr     a
        mov     r5,a
        mov     r7,a
        lcall   f_66a5
        mov     dptr,#0x0511
        mov     a,r7
        movx    @dptr,a
        mov     r3,#0x01
        mov     r2,#0x05
        mov     r1,#0x0d
        clr     a
        mov     r5,a
        mov     r7,#0x01
        lcall   f_66a5
        mov     dptr,#0x0511
        movx    a,@dptr
        xrl     a,#0x01
        jz      l_4f95
        ljmp    l_512b
l_4f95:
        mov     a,r7
        xrl     a,#0x01
        jz      l_4f9d
        ljmp    l_512b
l_4f9d:
        mov     dptr,#0x050d
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x050b
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        setb    c
        subb    a,r7
        mov     a,r4
        subb    a,r6
        jc      l_4fb9
        mov     r6,ar4
        mov     r7,ar5
        sjmp    l_4fb9
l_4fb9:
        mov     dptr,#0x050f
        mov     a,r6
        movx    @dptr,a
        inc     dptr
        mov     a,r7
        movx    @dptr,a
        mov     r3,#0x96
        mov     r2,#0x00
        mov     r5,#0x18
        mov     r4,#0x00
        lcall   f_aeaf
        mov     dptr,#0x050f
        mov     a,r6
        movx    @dptr,a
        mov     r4,a
        inc     dptr
        mov     a,r7
        movx    @dptr,a
        mov     r5,a
        clr     a
        mov     r7,a
        lcall   f_43ea
        mov     r5,#0x01
        lcall   f_669d
        mov     r3,#0x01
        mov     r2,#0x05
        mov     r1,#0x0d
        mov     r5,#0x01
        mov     r7,#0x01
        lcall   f_66a5
        mov     dptr,#0x050d
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x050b
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        clr     c
        subb    a,r7
        mov     a,r4
        subb    a,r6
        jnc     l_5009
        mov     r6,ar4
        mov     r7,ar5
        sjmp    l_5009
l_5009:
        mov     dptr,#0x050f
        mov     a,r6
        movx    @dptr,a
        inc     dptr
        mov     a,r7
        movx    @dptr,a
        mov     r3,#0x96
        mov     r2,#0x00
        mov     r5,#0x18
        mov     r4,#0x00
        lcall   f_aeaf
        mov     dptr,#0x050f
        mov     a,r6
        movx    @dptr,a
        mov     r4,a
        inc     dptr
        mov     a,r7
        movx    @dptr,a
        mov     r5,a
        mov     r7,#0x01
        lcall   f_43ea
        mov     r5,#0x02
        lcall   f_669d
        mov     r3,#0x01
        mov     r2,#0x05
        mov     r1,#0x0d
        mov     r5,#0x02
        mov     r7,#0x01
        lcall   f_66a5
        mov     dptr,#0x050d
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x050b
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        setb    c
        subb    a,r7
        mov     a,r4
        subb    a,r6
        jc      l_5059
        mov     r6,ar4
        mov     r7,ar5
        sjmp    l_5059
l_5059:
        mov     dptr,#0x050f
        mov     a,r6
        movx    @dptr,a
        inc     dptr
        mov     a,r7
        movx    @dptr,a
        mov     r3,#0xa0
        mov     r2,#0x00
        mov     r5,#0x1e
        mov     r4,#0x00
        lcall   f_aeaf
        mov     dptr,#0x050f
        mov     a,r6
        movx    @dptr,a
        mov     r4,a
        inc     dptr
        mov     a,r7
        movx    @dptr,a
        mov     r5,a
        mov     r7,#0x02
        lcall   f_43ea
        mov     r3,#0x01
        mov     r2,#0x05
        mov     r1,#0x0b
        mov     r5,#0x03
        clr     a
        mov     r7,a
        lcall   f_66a5
        mov     r3,#0x01
        mov     r2,#0x05
        mov     r1,#0x0d
        mov     r5,#0x03
        mov     r7,#0x01
        lcall   f_66a5
        mov     dptr,#0x050d
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x050b
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        clr     c
        subb    a,r7
        mov     a,r4
        subb    a,r6
        jnc     l_50b1
        mov     r6,ar4
        mov     r7,ar5
        sjmp    l_50b1
l_50b1:
        mov     dptr,#0x050f
        mov     a,r6
        movx    @dptr,a
        inc     dptr
        mov     a,r7
        movx    @dptr,a
        mov     r3,#0xa0
        mov     r2,#0x00
        mov     r5,#0x1e
        mov     r4,#0x00
        lcall   f_aeaf
        mov     dptr,#0x050f
        mov     a,r6
        movx    @dptr,a
        mov     r4,a
        inc     dptr
        mov     a,r7
        movx    @dptr,a
        mov     r5,a
        mov     r7,#0x03
        lcall   f_43ea
        mov     r3,#0x01
        mov     r2,#0x05
        mov     r1,#0x0b
        mov     r5,#0x04
        clr     a
        mov     r7,a
        lcall   f_66a5
        mov     r3,#0x01
        mov     r2,#0x05
        mov     r1,#0x0d
        mov     r5,#0x04
        mov     r7,#0x01
        lcall   f_66a5
        mov     dptr,#0x050d
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x050b
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        clr     c
        subb    a,r7
        mov     a,r4
        subb    a,r6
        jnc     l_5109
        mov     r6,ar4
        mov     r7,ar5
        sjmp    l_5109
l_5109:
        mov     dptr,#0x050f
        mov     a,r6
        movx    @dptr,a
        inc     dptr
        mov     a,r7
        movx    @dptr,a
        mov     r3,#0x3c
        mov     r2,#0x00
        mov     r5,#0x03
        mov     r4,#0x00
        lcall   f_aeaf
        mov     dptr,#0x050f
        mov     a,r6
        movx    @dptr,a
        mov     r4,a
        inc     dptr
        mov     a,r7
        movx    @dptr,a
        mov     r5,a
        mov     r7,#0x04
        lcall   f_43ea
l_512b:
        ret

        .org    0x512c
t_512c:
        .db     0x0d,0x0a
        .ascii  "YUV422"
        .db     0x00
        .db     0x0d,0x0a
        .ascii  "YUV444"
        .db     0x00
        .db     0x0d,0x0a
        .ascii  "RGB"
        .db     0x00
        .db     0x0d,0x0a
        .ascii  "tempR=%bx,tempG=%bx,tempB=%bx"
        .db     0x00
s_5164:
        .db     0x0d,0x0a
        .ascii  "TX%bx HDCP14"
        .db     0x00
s_5173:
        .db     0x0d,0x0a
        .ascii  "TX%bx HDCPNO"
        .db     0x00
s_5182:
        .db     0x0d,0x0a
        .ascii  "TX%bx HDCP%bx"
        .db     0x00
s_5192:
        .db     0x0d,0x0a
        .ascii  "TX0 video change"
        .db     0x00
s_51a5:
        .db     0x0d,0x0a
        .ascii  "TX1 video change"
        .db     0x00
s_51b8:
        .db     0x0d,0x0a
        .ascii  "extension count=%bx"
        .db     0x00
t_51ce:
        .db     0xf8
s_51cf:
        .db     0x70
t_51d0:
        .db     0x00,0xf8,0x70,0x00,0xf8,0xa0,0x05,0xf8,0xa0,0x05
t_51da:
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
t_525a:
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00

; 出力中のモニターの抜き差しとEDIDの変化を見張る。
        .org    0x52da
tx_watch:
        mov     dptr,#0x04f8
        mov     a,r7
        movx    @dptr,a
        clr     a
        inc     dptr
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        mov     a,r5
        xrl     a,#0x01
        jnz     l_531b
        mov     dptr,#0x04f8
        movx    a,@dptr
        mov     r7,a
        add     a,#<0x0b52
        mov     dpl,a
        clr     a
        addc    a,#>0x0b52
        mov     dph,a
        mov     a,#0xff
        movx    @dptr,a
        lcall   tx_has_hpd
        mov     r6,ar7
        mov     dptr,#0x04f8
        movx    a,@dptr
        mov     r7,a
        add     a,#<0x0b54
        mov     dpl,a
        clr     a
        addc    a,#>0x0b54
        mov     dph,a
        mov     a,r6
        movx    @dptr,a
        lcall   tx_has_termination
        mov     dptr,#0x04f8
        movx    a,@dptr
        add     a,#0x56
        ljmp    l_547c
l_531b:
        mov     dptr,#0x04f8
        movx    a,@dptr
        mov     r7,a
        lcall   tx_has_hpd
        mov     dptr,#0x04f9
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0x04f8
        movx    a,@dptr
        mov     r7,a
        lcall   tx_has_termination
        mov     dptr,#0x04fa
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0x04f8
        movx    a,@dptr
        mov     r7,a
        add     a,#<0x0b54
        mov     dpl,a
        clr     a
        addc    a,#>0x0b54
        mov     dph,a
        movx    a,@dptr
        mov     r6,a
        mov     dptr,#0x04f9
        movx    a,@dptr
        mov     r5,a
        cjne    a,ar6,l_5363
        mov     a,#0x56
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#0x0b
        mov     dph,a
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x04fa
        movx    a,@dptr
        xrl     a,r7
        jnz     l_5363
        ljmp    l_5485
l_5363:
        mov     a,r5
        jnz     l_539d
        mov     dptr,#0x04fa
        movx    a,@dptr
        xrl     a,#0x01
        jnz     l_539d
        mov     dptr,#0x04f8
        movx    a,@dptr
        mov     r7,a
        clr     a
        mov     r5,a
        lcall   f_835b
        mov     dptr,#0x04f8
        movx    a,@dptr
        mov     r3,a
        mov     r5,#0x01
        clr     a
        mov     r7,a
        lcall   edid_build
        mov     dptr,#0x04f8
        movx    a,@dptr
        mov     r7,a
        add     a,#<0x0b52
        mov     dpl,a
        clr     a
        addc    a,#>0x0b52
        mov     dph,a
        mov     a,#0x01
        movx    @dptr,a
        mov     r3,#0xff
        mov     r2,#>s_27ad
        mov     r1,#<s_27ad             ; "TX%bxHpd=Low"
        sjmp    l_53ca
l_539d:
        mov     dptr,#0x04f9
        movx    a,@dptr
        xrl     a,#0x01
        jnz     l_53d1
        inc     dptr
        movx    a,@dptr
        jnz     l_53d1
        mov     dptr,#0x04f8
        movx    a,@dptr
        mov     r7,a
        clr     a
        mov     r5,a
        lcall   f_835b
        mov     dptr,#0x04f8
        movx    a,@dptr
        mov     r7,a
        add     a,#<0x0b52
        mov     dpl,a
        clr     a
        addc    a,#>0x0b52
        mov     dph,a
        mov     a,#0x02
        movx    @dptr,a
        mov     r3,#0xff
        mov     r2,#>s_27bc
        mov     r1,#<s_27bc             ; "TX%bxRsen=Low"
l_53ca:
        mov     dptr,#0x0721
        mov     a,r7
        ljmp    l_545b
l_53d1:
        mov     dptr,#0x04f9
        movx    a,@dptr
        xrl     a,#0x01
        jz      l_53dc
        ljmp    l_545f
l_53dc:
        inc     dptr
        movx    a,@dptr
        xrl     a,#0x01
        jnz     l_545f
        mov     dptr,#0x04f8
        movx    a,@dptr
        mov     r3,a
        add     a,#<0x0b52
        mov     dpl,a
        clr     a
        addc    a,#>0x0b52
        mov     dph,a
        movx    a,@dptr
        xrl     a,#0x01
        jnz     l_543c
        mov     r5,a
        mov     r7,a
        lcall   edid_build
        mov     a,r7
        mov     dptr,#0x04f8
        jz      l_543f
        movx    a,@dptr
        mov     r7,a
        add     a,#<tx_source
        mov     dpl,a
        clr     a
        addc    a,#>tx_source
        mov     dph,a
        movx    a,@dptr
        add     a,#<rx_state
        mov     dpl,a
        clr     a
        addc    a,#>rx_state
        mov     dph,a
        mov     a,#0x02
        movx    @dptr,a
        mov     a,#<tx_source
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#>tx_source
        mov     dph,a
        movx    a,@dptr
        mov     r7,a
        mov     r5,#0x01
        lcall   rx_hpd_low
        mov     r3,#0xff
        mov     r2,#>s_27cc
        mov     r1,#<s_27cc             ; "TX%bxEdidchg1"
        mov     dptr,#0x04f8
        movx    a,@dptr
        mov     dptr,#0x0721
        movx    @dptr,a
        lcall   printf
        sjmp    l_544e
l_543c:
        mov     dptr,#0x04f8
l_543f:
        movx    a,@dptr
        mov     r7,a
        lcall   f_adb4
        mov     dptr,#0x04f8
        movx    a,@dptr
        mov     r7,a
        mov     r5,#0x01
        lcall   f_3d9b
l_544e:
        mov     r3,#0xff
        mov     r2,#>s_277e
        mov     r1,#<s_277e             ; "TX%bxHpdRsen ALL High"
        mov     dptr,#0x04f8
        movx    a,@dptr
        mov     dptr,#0x0721
l_545b:
        movx    @dptr,a
        lcall   printf
l_545f:
        mov     dptr,#0x04f9
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x04f8
        movx    a,@dptr
        mov     r6,a
        add     a,#<0x0b54
        mov     dpl,a
        clr     a
        addc    a,#>0x0b54
        mov     dph,a
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0x04fa
        movx    a,@dptr
        mov     r7,a
        mov     a,#0x56
        add     a,r6
l_547c:
        mov     dpl,a
        clr     a
        addc    a,#0x0b
        mov     dph,a
        mov     a,r7
        movx    @dptr,a
l_5485:
        ret

; PCとの接続の状態(f_b3e9が返す0〜2。HDCPの種類と見られる)が、6回調べるうちに3回変わったら1を返す。
        .org    0x5486
rx_hdcp_unstable:
        mov     dptr,#0x0502
        mov     a,r7
        movx    @dptr,a
        clr     a
        inc     dptr
        movx    @dptr,a
        mov     dptr,#0x0507
        mov     a,#0xff
        movx    @dptr,a
        mov     dptr,#0x050a
        mov     a,#0x03
        movx    @dptr,a
        mov     dptr,#board_type
        movx    a,@dptr
        mov     r1,a
        swap    a
        anl     a,#0xf0
        mov     r6,a
        mov     dptr,#tx_route
        movx    a,@dptr
        mov     r5,a
        add     a,r6
        mov     r4,a
        mov     dptr,#t_e6c2
        movc    a,@a+dptr
        mov     r3,a
        mov     dptr,#0x0505
        movx    @dptr,a
        mov     a,r4
        mov     dptr,#t_e6e2
        movc    a,@a+dptr
        mov     dptr,#0x0506
        movx    @dptr,a
        mov     a,r7
        xrl     a,r3
        jz      l_54c3
        ljmp    l_5566
l_54c3:
        inc     dptr
        mov     a,#0xff
        movx    @dptr,a
        mov     a,r5
        add     a,r6
        mov     r7,a
        mov     dptr,#t_e682
        movc    a,@a+dptr
        mov     r6,a
        mov     dptr,#0x0508
        movx    @dptr,a
        mov     a,r7
        mov     dptr,#t_e6a2
        movc    a,@a+dptr
        mov     dptr,#0x0509
        movx    @dptr,a
        mov     dptr,#0x0502
        movx    a,@dptr
        mov     r7,a
        cjne    a,ar6,l_54e9
        clr     a
        mov     dptr,#0x0507
        movx    @dptr,a
l_54e9:
        mov     dptr,#0x0509
        movx    a,@dptr
        cjne    a,ar7,l_54f6
        mov     dptr,#0x0507
        mov     a,#0x01
        movx    @dptr,a
l_54f6:
        mov     dptr,#0x0507
        movx    a,@dptr
        mov     r5,a
        cpl     a
        jz      l_5566
        clr     a
        mov     r7,a
        lcall   f_b3e9
        mov     dptr,#0x0504
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0x050a
        movx    a,@dptr
        mov     r7,a
        add     a,acc
        mov     r5,a
        clr     a
        rlc     a
        mov     r4,a
        mov     dptr,#0x0bd2
        movx    a,@dptr
        clr     c
        subb    a,r5
        mov     a,r4
        xrl     a,#0x80
        mov     r0,a
        mov     a,#0x80
        subb    a,r0
        jnc     l_555d
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        mov     dptr,#0x0504
        movx    a,@dptr
        mov     r6,a
        mov     dptr,#0x0bce
        movx    a,@dptr
        xrl     a,r6
        jz      l_553b
        mov     a,r6
        movx    @dptr,a
        mov     dptr,#0x0bd0
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        sjmp    l_5540
l_553b:
        mov     dptr,#0x04cf
        mov     a,r6
        movx    @dptr,a
l_5540:
        mov     dptr,#0x0bd0
        movx    a,@dptr
        cjne    a,ar7,l_5566
        mov     dptr,#0x0bce
        mov     a,#0xff
        movx    @dptr,a
        clr     a
        mov     dptr,#0x0bd0
        movx    @dptr,a
        mov     dptr,#0x0bd2
        movx    @dptr,a
        mov     dptr,#0x0503
        inc     a
        movx    @dptr,a
        sjmp    l_5566
l_555d:
        clr     a
        mov     dptr,#0x0bd0
        movx    @dptr,a
        mov     dptr,#0x0bd2
        movx    @dptr,a
l_5566:
        mov     dptr,#0x0505
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0502
        movx    a,@dptr
        mov     r6,a
        xrl     a,r7
        jz      l_5576
        ljmp    l_5627
l_5576:
        mov     dptr,#0x0507
        mov     a,#0xff
        movx    @dptr,a
        mov     dptr,#board_type
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r7,a
        mov     dptr,#tx_route
        movx    a,@dptr
        add     a,r7
        mov     r7,a
        mov     dptr,#t_e682
        movc    a,@a+dptr
        mov     r5,a
        mov     dptr,#0x0508
        movx    @dptr,a
        mov     a,r7
        mov     dptr,#t_e6a2
        movc    a,@a+dptr
        mov     dptr,#0x0509
        movx    @dptr,a
        mov     a,r6
        cjne    a,ar5,l_55a5
        clr     a
        mov     dptr,#0x0507
        movx    @dptr,a
l_55a5:
        mov     dptr,#0x0509
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0502
        movx    a,@dptr
        cjne    a,ar7,l_55b7
        mov     dptr,#0x0507
        mov     a,#0x01
        movx    @dptr,a
l_55b7:
        mov     dptr,#0x0507
        movx    a,@dptr
        mov     r5,a
        cpl     a
        jz      l_5627
        clr     a
        mov     r7,a
        lcall   f_b3e9
        mov     dptr,#0x0504
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0x050a
        movx    a,@dptr
        mov     r7,a
        add     a,acc
        mov     r5,a
        clr     a
        rlc     a
        mov     r4,a
        mov     dptr,#0x0bd3
        movx    a,@dptr
        clr     c
        subb    a,r5
        mov     a,r4
        xrl     a,#0x80
        mov     r0,a
        mov     a,#0x80
        subb    a,r0
        jnc     l_561e
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        mov     dptr,#0x0504
        movx    a,@dptr
        mov     r6,a
        mov     dptr,#0x0bcf
        movx    a,@dptr
        xrl     a,r6
        jz      l_55fc
        mov     a,r6
        movx    @dptr,a
        mov     dptr,#0x0bd1
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        sjmp    l_5601
l_55fc:
        mov     dptr,#0x04d0
        mov     a,r6
        movx    @dptr,a
l_5601:
        mov     dptr,#0x0bd1
        movx    a,@dptr
        cjne    a,ar7,l_5627
        mov     dptr,#0x0bcf
        mov     a,#0xff
        movx    @dptr,a
        clr     a
        mov     dptr,#0x0bd1
        movx    @dptr,a
        mov     dptr,#0x0bd3
        movx    @dptr,a
        mov     dptr,#0x0503
        inc     a
        movx    @dptr,a
        sjmp    l_5627
l_561e:
        clr     a
        mov     dptr,#0x0bd1
        movx    @dptr,a
        mov     dptr,#0x0bd3
        movx    @dptr,a
l_5627:
        mov     dptr,#0x0503
        movx    a,@dptr
        mov     r7,a
        ret
l_562d:
        mov     r3,ar7
        mov     dptr,#0x04fe
        lcall   c51_lstkxdata
        .db     0x00,0x00,0x00,0x00
        mov     a,r3
        dec     a
        jnz     l_5640
        ljmp    l_56f9
l_5640:
        inc     a
        jz      l_5646
        ljmp    l_57c1
l_5646:
        mov     dptr,#0x04fe
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     r0,#0x08
        lcall   f_0e3c
        mov     dptr,#0x04fe
        lcall   c51_lstxdata
        mov     dptr,#0x04fe
        movx    a,@dptr
        mov     r0,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r3,a
        mov     dptr,#0xe558
        movx    a,@dptr
        anl     a,#0x07
        mov     r7,a
        clr     a
        mov     r4,a
        mov     r5,a
        mov     r6,a
        mov     a,r3
        add     a,r7
        mov     r7,a
        mov     a,r6
        addc    a,r2
        mov     r6,a
        mov     a,r5
        addc    a,r1
        mov     r5,a
        mov     a,r4
        addc    a,r0
        mov     r4,a
        mov     dptr,#0x04fe
        lcall   c51_lstxdata
        mov     dptr,#0x04fe
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     r0,#0x08
        lcall   f_0e3c
        mov     dptr,#0x04fe
        lcall   c51_lstxdata
        mov     dptr,#0x04fe
        movx    a,@dptr
        mov     r0,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r3,a
        mov     dptr,#0xe559
        movx    a,@dptr
        mov     r7,a
        clr     a
        mov     r4,a
        mov     r5,a
        mov     r6,a
        mov     a,r3
        add     a,r7
        mov     r7,a
        mov     a,r6
        addc    a,r2
        mov     r6,a
        mov     a,r5
        addc    a,r1
        mov     r5,a
        mov     a,r4
        addc    a,r0
        mov     r4,a
        mov     dptr,#0x04fe
        lcall   c51_lstxdata
        mov     dptr,#0x04fe
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     r0,#0x08
        lcall   f_0e3c
        mov     dptr,#0x04fe
        lcall   c51_lstxdata
        mov     dptr,#0x04fe
        movx    a,@dptr
        mov     r0,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r3,a
        mov     dptr,#0xe55a
        ljmp    l_57a9
l_56f9:
        mov     dptr,#0x04fe
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     r0,#0x08
        lcall   f_0e3c
        mov     dptr,#0x04fe
        lcall   c51_lstxdata
        mov     dptr,#0x04fe
        movx    a,@dptr
        mov     r0,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r3,a
        mov     dptr,#0xe568
        movx    a,@dptr
        anl     a,#0x07
        mov     r7,a
        clr     a
        mov     r4,a
        mov     r5,a
        mov     r6,a
        mov     a,r3
        add     a,r7
        mov     r7,a
        mov     a,r6
        addc    a,r2
        mov     r6,a
        mov     a,r5
        addc    a,r1
        mov     r5,a
        mov     a,r4
        addc    a,r0
        mov     r4,a
        mov     dptr,#0x04fe
        lcall   c51_lstxdata
        mov     dptr,#0x04fe
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     r0,#0x08
        lcall   f_0e3c
        mov     dptr,#0x04fe
        lcall   c51_lstxdata
        mov     dptr,#0x04fe
        movx    a,@dptr
        mov     r0,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r3,a
        mov     dptr,#0xe569
        movx    a,@dptr
        mov     r7,a
        clr     a
        mov     r4,a
        mov     r5,a
        mov     r6,a
        mov     a,r3
        add     a,r7
        mov     r7,a
        mov     a,r6
        addc    a,r2
        mov     r6,a
        mov     a,r5
        addc    a,r1
        mov     r5,a
        mov     a,r4
        addc    a,r0
        mov     r4,a
        mov     dptr,#0x04fe
        lcall   c51_lstxdata
        mov     dptr,#0x04fe
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     r0,#0x08
        lcall   f_0e3c
        mov     dptr,#0x04fe
        lcall   c51_lstxdata
        mov     dptr,#0x04fe
        movx    a,@dptr
        mov     r0,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r3,a
        mov     dptr,#0xe56a
l_57a9:
        movx    a,@dptr
        mov     r7,a
        clr     a
        mov     r4,a
        mov     r5,a
        mov     r6,a
        mov     a,r3
        add     a,r7
        mov     r7,a
        mov     a,r6
        addc    a,r2
        mov     r6,a
        mov     a,r5
        addc    a,r1
        mov     r5,a
        mov     a,r4
        addc    a,r0
        mov     r4,a
        mov     dptr,#0x04fe
        lcall   c51_lstxdata
l_57c1:
        mov     dptr,#0x04fe
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        ret

        .org    0x57d0
f_57d0:
        mov     dptr,#0x0551
        mov     a,r5
        movx    @dptr,a
        inc     dptr
        mov     a,r3
        movx    @dptr,a
        inc     dptr
        mov     a,r2
        movx    @dptr,a
        inc     dptr
        mov     a,r1
        movx    @dptr,a
        mov     dptr,#0x0550
        mov     a,r7
        movx    @dptr,a
        clr     a
        mov     dptr,#0x0559
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        mov     r3,#0x01
        mov     dptr,#0x0561
        inc     a
        movx    @dptr,a
        inc     dptr
        mov     a,#0x05
        movx    @dptr,a
        inc     dptr
        mov     a,#0x58
        movx    @dptr,a
        mov     r2,#0x05
        mov     r1,#0x57
        mov     r5,#0x02
        lcall   f_9ee8
        clr     a
        mov     r4,a
l_5804:
        mov     dptr,#0x0550
        movx    a,@dptr
        mov     r6,a
        mov     b,#0x2e
        mul     ab
        add     a,#<0x084a
        mov     dpl,a
        clr     a
        addc    a,#>0x084a
        mov     dph,a
        movx    a,@dptr
        mov     r5,a
        mov     a,r4
        clr     c
        subb    a,r5
        jc      l_5820
        ljmp    l_5966
l_5820:
        mov     a,r6
        mov     b,#0x2e
        mul     ab
        add     a,#<0x084b
        mov     dpl,a
        clr     a
        addc    a,#>0x084b
        mov     dph,a
        mov     a,dpl
        add     a,r4
        mov     dpl,a
        clr     a
        addc    a,dph
        mov     dph,a
        movx    a,@dptr
        xrl     a,#0x07
        jz      l_5840
        ljmp    l_5962
l_5840:
        mov     dptr,#0x0550
        movx    a,@dptr
        mov     b,#0x2e
        mul     ab
        add     a,#<0x085a
        mov     dpl,a
        clr     a
        addc    a,#>0x085a
        mov     dph,a
        mov     a,dpl
        add     a,r4
        mov     dpl,a
        clr     a
        addc    a,dph
        mov     dph,a
        movx    a,@dptr
        mov     r5,a
        mov     a,r6
        mov     b,#0x80
        mul     ab
        add     a,#<0x074a
        mov     dpl,a
        clr     a
        addc    a,#>0x074a
        mov     dph,a
        mov     a,dpl
        add     a,r5
        mov     dpl,a
        clr     a
        addc    a,dph
        mov     dph,a
        movx    a,@dptr
        mov     r6,a
        mov     dptr,#0x0551
        movx    a,@dptr
        mov     r5,a
        mov     a,r6
        xrl     a,r5
        jz      l_5883
        ljmp    l_5962
l_5883:
        mov     dptr,#0x0559
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        mov     dptr,#0x0550
        movx    a,@dptr
        mov     b,#0x2e
        mul     ab
        add     a,#<0x0869
        mov     dpl,a
        clr     a
        addc    a,#>0x0869
        mov     dph,a
        mov     a,dpl
        add     a,r4
        mov     dpl,a
        clr     a
        addc    a,dph
        mov     dph,a
        movx    a,@dptr
        dec     a
        mov     dptr,#0x0556
        movx    @dptr,a
        clr     a
        mov     r7,a
l_58ac:
        mov     dptr,#0x0556
        movx    a,@dptr
        mov     r6,a
        mov     a,r7
        clr     c
        subb    a,r6
        jc      l_58b9
        ljmp    l_5962
l_58b9:
        mov     dptr,#0x0550
        movx    a,@dptr
        mov     r6,a
        mov     b,#0x2e
        mul     ab
        add     a,#<0x085a
        mov     dpl,a
        clr     a
        addc    a,#>0x085a
        mov     dph,a
        mov     a,dpl
        add     a,r4
        mov     dpl,a
        clr     a
        addc    a,dph
        mov     dph,a
        movx    a,@dptr
        add     a,r7
        mov     r5,a
        mov     a,r6
        mov     b,#0x80
        mul     ab
        add     a,#<0x074b
        mov     dpl,a
        clr     a
        addc    a,#>0x074b
        mov     dph,a
        mov     a,dpl
        add     a,r5
        mov     dpl,a
        clr     a
        addc    a,dph
        mov     dph,a
        movx    a,@dptr
        mov     dptr,#0x055b
        movx    @dptr,a
        clr     a
        mov     dptr,#0x0555
        movx    @dptr,a
l_58fa:
        mov     dptr,#0x055b
        movx    a,@dptr
        jnb     acc.0,l_5941
        mov     dptr,#0x0559
        movx    a,@dptr
        mov     r6,a
        mov     dptr,#0x0557
        movx    a,@dptr
        add     a,r6
        mov     r6,a
        mov     dptr,#0x0550
        movx    a,@dptr
        mov     b,#0x80
        mul     ab
        add     a,#<0x074a
        mov     dpl,a
        clr     a
        addc    a,#>0x074a
        mov     dph,a
        mov     a,dpl
        add     a,r6
        mov     dpl,a
        clr     a
        addc    a,dph
        mov     dph,a
        movx    a,@dptr
        mov     r6,a
        mov     dptr,#0x0552
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x055a
        movx    a,@dptr
        mov     dpl,a
        mov     dph,#0x00
        mov     a,r6
        lcall   c51_cstoptr
l_5941:
        mov     dptr,#0x055a
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        mov     dptr,#0x0559
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        mov     dptr,#0x055b
        movx    a,@dptr
        clr     c
        rrc     a
        movx    @dptr,a
        mov     dptr,#0x0555
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        movx    a,@dptr
        cjne    a,#0x08,l_58fa
        inc     r7
        ljmp    l_58ac
l_5962:
        inc     r4
        ljmp    l_5804
l_5966:
        ret

; 出力ポートの状態を1つ進める。
        .org    0x5967
tx_stage:
        clr     a
        mov     dptr,#0x04ea
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        mov     dptr,#0x0b84
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        movx    a,@dptr
        anl     a,#0x01
        movx    @dptr,a
        movx    a,@dptr
        mov     r7,a
        add     a,#<0x04d9
        mov     dpl,a
        clr     a
        addc    a,#>0x04d9
        mov     dph,a
        movx    a,@dptr
        jnz     l_598d
        ljmp    l_5afc
l_598d:
        mov     a,#<tx_source
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#>tx_source
        mov     dph,a
        movx    a,@dptr
        mov     dptr,#0x04ea
        movx    @dptr,a
        mov     r3,#0x01
        mov     r2,#>tx_state
        mov     r1,#<tx_state
        lcall   tx_check_monitor
        mov     dptr,#0x0b84
        movx    a,@dptr
        mov     r7,a
        add     a,#<tx_state
        mov     dpl,a
        clr     a
        addc    a,#>tx_state
        mov     dph,a
        movx    a,@dptr
        xrl     a,#0x02
        jnz     l_59f6
        mov     r5,a
        lcall   f_8b22
        mov     a,r7
        jnz     l_59c2
        ljmp    l_5a5c
l_59c2:
        mov     dptr,#0x0b84
        movx    a,@dptr
        mov     r7,a
        mov     r5,#0x01
        lcall   f_9641
        mov     dptr,#0x0b84
        movx    a,@dptr
        mov     r7,a
        add     a,#<tx_state
        mov     dpl,a
        clr     a
        addc    a,#>tx_state
        mov     dph,a
        clr     a
        movx    @dptr,a
        lcall   tx_has_hpd
        mov     a,r7
        jnz     l_59ee
        mov     dptr,#0x0b84
        movx    a,@dptr
        mov     r3,a
        mov     r5,#0x01
        clr     a
        mov     r7,a
        lcall   edid_build
l_59ee:
        mov     r3,#0xff
        mov     r2,#>s_283e
        mov     r1,#<s_283e             ; "TX%bxStage=HL"
        sjmp    l_5a51
l_59f6:
        mov     dptr,#0x0b84
        movx    a,@dptr
        mov     r7,a
        add     a,#<tx_state
        mov     dpl,a
        clr     a
        addc    a,#>tx_state
        mov     dph,a
        movx    a,@dptr
        xrl     a,#0x01
        jnz     l_5a5c
        mov     r5,a
        lcall   f_9641
        mov     a,r7
        jz      l_5a5c
        lcall   f_1dd6
        mov     dptr,#0x0b84
        movx    a,@dptr
        mov     r3,a
        add     a,#<tx_state
        mov     dpl,a
        clr     a
        addc    a,#>tx_state
        mov     dph,a
        mov     a,#0x03
        movx    @dptr,a
        clr     a
        mov     r5,a
        mov     r7,a
        lcall   edid_build
        mov     a,r7
        jz      l_5a4b
        mov     dptr,#0x04ea
        movx    a,@dptr
        mov     r7,a
        add     a,#<rx_state
        mov     dpl,a
        clr     a
        addc    a,#>rx_state
        mov     dph,a
        mov     a,#0x02
        movx    @dptr,a
        mov     r5,#0x01
        lcall   rx_hpd_low
        mov     r3,#0xff
        mov     r2,#>s_284e
        mov     r1,#<s_284e             ; "TX%bxEdidChg0"
        sjmp    l_5a51
l_5a4b:
        mov     r3,#0xff
        mov     r2,#>s_285e
        mov     r1,#<s_285e             ; "TX%bxStage=LH"
l_5a51:
        mov     dptr,#0x0b84
        movx    a,@dptr
        mov     dptr,#0x0721
        movx    @dptr,a
        lcall   printf
l_5a5c:
        mov     dptr,#0x04ea
        movx    a,@dptr
        add     a,#<rx_state
        mov     dpl,a
        clr     a
        addc    a,#>rx_state
        mov     dph,a
        movx    a,@dptr
        xrl     a,#0x03
        jz      l_5a71
        ljmp    l_5afc
l_5a71:
        mov     dptr,#0x0b84
        movx    a,@dptr
        mov     r7,a
        add     a,#<tx_state
        mov     dpl,a
        clr     a
        addc    a,#>tx_state
        mov     dph,a
        movx    a,@dptr
        cjne    a,#0x03,l_5a9c
        clr     a
        mov     r5,a
        lcall   tx_start
        mov     a,r7
        jz      l_5afc
        mov     dptr,#0x0b84
        movx    a,@dptr
        add     a,#<tx_state
        mov     dpl,a
        clr     a
        addc    a,#>tx_state
        mov     dph,a
        mov     a,#0x04
        movx    @dptr,a
        ret
l_5a9c:
        mov     dptr,#0x0b84
        movx    a,@dptr
        add     a,#<tx_state
        mov     dpl,a
        clr     a
        addc    a,#>tx_state
        mov     dph,a
        movx    a,@dptr
        xrl     a,#0x04
        jnz     l_5afc
        mov     r7,#0x02
        lcall   f_cb1d
        mov     dptr,#0x0b84
        movx    a,@dptr
        mov     r7,a
        clr     a
        mov     r5,a
        lcall   tx_watch
        mov     dptr,#0x0b84
        movx    a,@dptr
        mov     r7,a
        lcall   f_9b7d
        mov     dptr,#0x0b84
        movx    a,@dptr
        mov     r7,a
        clr     a
        mov     r5,a
        lcall   f_3d9b
        mov     dptr,#0x04ed
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0x0b84
        movx    a,@dptr
        mov     r7,a
        clr     a
        mov     r5,a
        lcall   f_d31c
        mov     a,r7
        jz      l_5afc
        mov     dptr,#0x0b84
        movx    a,@dptr
        mov     r7,a
        lcall   tx_stop
        lcall   f_1dd6
        mov     dptr,#0x0b84
        movx    a,@dptr
        add     a,#<tx_state
        mov     dpl,a
        clr     a
        addc    a,#>tx_state
        mov     dph,a
        mov     a,#0x03
        movx    @dptr,a
l_5afc:
        ret

        .org    0x5afd
f_5afd:
        mov     dptr,#0x04ff
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0xe1b1
        movx    a,@dptr
        xrl     a,#0x1f
        jz      l_5b0d
        ljmp    l_5c8a
l_5b0d:
        mov     dptr,#0xe1b5
        movx    a,@dptr
        xrl     a,#0x1f
        jz      l_5b18
        ljmp    l_5c8a
l_5b18:
        mov     dptr,#board_type
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r7,a
        mov     dptr,#tx_route
        movx    a,@dptr
        add     a,r7
        mov     r7,a
        mov     dptr,#t_e682
        movc    a,@a+dptr
        mov     r6,a
        mov     a,r7
        mov     dptr,#t_e6a2
        movc    a,@a+dptr
        mov     dptr,#0x0500
        movx    @dptr,a
        mov     dptr,#0x04ff
        movx    a,@dptr
        mov     r7,a
        mov     a,r6
        xrl     a,r7
        jz      l_5b40
        ljmp    l_5be0
l_5b40:
        mov     dptr,#tx_source
        movx    a,@dptr
        mov     r6,a
        mov     a,r7
        xrl     a,r6
        jnz     l_5b81
        mov     r7,a
        lcall   tx_has_termination
        mov     a,r7
        xrl     a,#0x01
        jz      l_5b5c
        clr     a
        mov     r7,a
        lcall   tx_has_hpd
        mov     a,r7
        xrl     a,#0x01
        jnz     l_5b81
l_5b5c:
        mov     dptr,#0xf26d
        movx    a,@dptr
        jb      acc.7,l_5b6a
        mov     dptr,#0xf36d
        movx    a,@dptr
        jnb     acc.7,l_5b7f
l_5b6a:
        mov     dptr,#0x04d1
        movx    a,@dptr
        mov     r5,a
        cjne    a,#0x02,l_5b74
        sjmp    l_5bb7
l_5b74:
        mov     a,r5
        mov     dptr,#0xf220
        cjne    a,#0x01,l_5b7d
        sjmp    l_5bc6
l_5b7d:
        sjmp    l_5bd3
l_5b7f:
        sjmp    l_5bd9
l_5b81:
        mov     dptr,#tx_source+1
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x04ff
        movx    a,@dptr
        xrl     a,r7
        jnz     l_5be0
        mov     r7,#0x01
        lcall   tx_has_termination
        mov     a,r7
        xrl     a,#0x01
        jz      l_5ba1
        mov     r7,#0x01
        lcall   tx_has_hpd
        mov     a,r7
        xrl     a,#0x01
        jnz     l_5be0
l_5ba1:
        mov     dptr,#0xf26d
        movx    a,@dptr
        jb      acc.7,l_5baf
        mov     dptr,#0xf36d
        movx    a,@dptr
        jnb     acc.7,l_5bd9
l_5baf:
        mov     dptr,#0x04d2
        movx    a,@dptr
        mov     r5,a
        cjne    a,#0x02,l_5bbf
l_5bb7:
        mov     dptr,#0xf220
        movx    a,@dptr
        orl     a,#0x01
        sjmp    l_5bc9
l_5bbf:
        mov     a,r5
        mov     dptr,#0xf220
        cjne    a,#0x01,l_5bd3
l_5bc6:
        movx    a,@dptr
        anl     a,#0xfe
l_5bc9:
        movx    @dptr,a
        mov     dptr,#0xf241
        movx    a,@dptr
        orl     a,#0x01
        movx    @dptr,a
        sjmp    l_5be0
l_5bd3:
        movx    a,@dptr
        anl     a,#0xfe
        movx    @dptr,a
        sjmp    l_5bd9
l_5bd9:
        mov     dptr,#0xf241
        movx    a,@dptr
        anl     a,#0xfe
        movx    @dptr,a
l_5be0:
        mov     dptr,#0x04ff
        movx    a,@dptr
        mov     r7,a
        inc     dptr
        movx    a,@dptr
        xrl     a,r7
        jz      l_5bed
        ljmp    l_5c8a
l_5bed:
        mov     dptr,#tx_source
        movx    a,@dptr
        mov     r6,a
        mov     a,r7
        xrl     a,r6
        jnz     l_5c2c
        mov     r7,a
        lcall   tx_has_termination
        mov     a,r7
        xrl     a,#0x01
        jz      l_5c09
        clr     a
        mov     r7,a
        lcall   tx_has_hpd
        mov     a,r7
        xrl     a,#0x01
        jnz     l_5c2c
l_5c09:
        mov     dptr,#0xf26d
        movx    a,@dptr
        jb      acc.7,l_5c17
        mov     dptr,#0xf36d
        movx    a,@dptr
        jnb     acc.7,l_5c83
l_5c17:
        mov     dptr,#0x04d1
        movx    a,@dptr
        mov     r5,a
        cjne    a,#0x02,l_5c21
        sjmp    l_5c62
l_5c21:
        mov     a,r5
        mov     dptr,#0xf320
        cjne    a,#0x01,l_5c2a
        sjmp    l_5c71
l_5c2a:
        sjmp    l_5c7d
l_5c2c:
        mov     dptr,#tx_source+1
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x04ff
        movx    a,@dptr
        xrl     a,r7
        jnz     l_5c8a
        mov     r7,#0x01
        lcall   tx_has_termination
        mov     a,r7
        xrl     a,#0x01
        jz      l_5c4c
        mov     r7,#0x01
        lcall   tx_has_hpd
        mov     a,r7
        xrl     a,#0x01
        jnz     l_5c8a
l_5c4c:
        mov     dptr,#0xf26d
        movx    a,@dptr
        jb      acc.7,l_5c5a
        mov     dptr,#0xf36d
        movx    a,@dptr
        jnb     acc.7,l_5c83
l_5c5a:
        mov     dptr,#0x04d2
        movx    a,@dptr
        mov     r5,a
        cjne    a,#0x02,l_5c6a
l_5c62:
        mov     dptr,#0xf320
        movx    a,@dptr
        orl     a,#0x01
        sjmp    l_5c74
l_5c6a:
        mov     a,r5
        mov     dptr,#0xf320
        cjne    a,#0x01,l_5c7d
l_5c71:
        movx    a,@dptr
        anl     a,#0xfe
l_5c74:
        movx    @dptr,a
        mov     dptr,#0xf341
        movx    a,@dptr
        orl     a,#0x01
        movx    @dptr,a
        ret
l_5c7d:
        movx    a,@dptr
        anl     a,#0xfe
        movx    @dptr,a
        sjmp    l_5c83
l_5c83:
        mov     dptr,#0xf341
        movx    a,@dptr
        anl     a,#0xfe
        movx    @dptr,a
l_5c8a:
        ret

; 初期化してから各処理を順に回し続ける。
        .org    0x5c8b
main:
        lcall   timer0_init
        lcall   uart_init
l_5c91:
        mov     dptr,#0x0be5
        movx    a,@dptr
        dec     a
        jz      l_5d0a
        dec     a
        jnz     l_5c9e
        ljmp    l_5d74
l_5c9e:
        dec     a
        jnz     l_5ca4
        ljmp    l_5db2
l_5ca4:
        dec     a
        jnz     l_5caa
        ljmp    l_5dd9
l_5caa:
        add     a,#0x04
        jz      l_5cb1
        ljmp    l_5dff
l_5cb1:
        mov     r3,#0x01
        mov     r2,#0x0b
        mov     r1,#0xe6
        mov     r5,#0x28
        mov     r4,#0x00
        lcall   elapsed
        mov     a,r7
        jz      l_5c91
        lcall   f_de54
        clr     a
        mov     r7,a
        lcall   f_ddca
        lcall   f_d0db
        lcall   state_init
        lcall   hw_init
        mov     r7,#0x01
        lcall   rx_switch
        mov     r7,#0x01
        lcall   host_select
        mov     r7,#0x01
        lcall   host_flash
        mov     r7,#0x01
        lcall   f_a8f3
        mov     r7,#0x01
        lcall   f_a50b
        mov     r5,#0x01                ; EDIDを用意するまでHPDは下げておく。上げるのはrx_detectの段階1
        mov     r7,#0x04
        lcall   rx_hpd_gpio
        clr     a
        mov     r5,a
        mov     r7,#0x02
        lcall   gpio_write
        clr     a
        mov     r5,a
        mov     r7,#0x01
        lcall   gpio_write
        clr     a
        mov     r5,a
        mov     r7,#0xff
        lcall   gpio_write
        ljmp    l_5d9c
l_5d0a:
        mov     r3,#0x01
        mov     r2,#0x0b
        mov     r1,#0xe6
        mov     r5,#0x70
        mov     r4,#0x17
        lcall   elapsed
        mov     a,r7
        jnz     l_5d1d
        ljmp    l_5c91
l_5d1d:
        mov     r7,#0xff
        lcall   f_d219
        lcall   f_c59c
        mov     r5,#0x01
        mov     r7,#0x04
        lcall   rx_hpd_gpio
        mov     r5,#0x01
        mov     r7,#0x02
        lcall   gpio_write
        mov     r5,#0x01
        mov     r7,#0x01
        lcall   gpio_write
        mov     r5,#0x01
        mov     r7,#0xff
        lcall   gpio_write
        mov     r5,#0x01
        mov     r7,#0xff
        lcall   gpio_write
        mov     r5,#0x01
        mov     r7,#0xff
        lcall   gpio_write
        mov     dptr,#tx_source
        movx    a,@dptr
        mov     r7,a
        mov     r5,#0x01
        lcall   rx_hpd_gpio
        mov     dptr,#tx_source+1
        movx    a,@dptr
        mov     r7,a
        mov     r5,#0x01
        lcall   rx_hpd_gpio
        mov     dptr,#0x04e1
        movx    a,@dptr
        mov     r7,a
        lcall   f_ce33
        mov     r5,#0x01
        mov     r7,#0xff
        lcall   gpio_write
        sjmp    l_5dd0
l_5d74:
        mov     dptr,#0x04c6
        movx    a,@dptr
        cjne    a,#0x01,l_5d92
        clr     a
        mov     r7,a
        lcall   f_97d0
        lcall   rx_select
        lcall   f_c372
        lcall   rx_stage
        lcall   tx_stage
        lcall   f_defe
        ljmp    l_5c91
l_5d92:
        clr     a
        mov     r7,a
        lcall   cec_task
        clr     a
        mov     r7,a
        lcall   f_da04
l_5d9c:
        mov     dptr,#tick
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0be6
        lcall   c51_lstxdata
        sjmp    l_5dd0
l_5db2:
        lcall   f_defe
        mov     r3,#0x01
        mov     r2,#0x0b
        mov     r1,#0xe6
        mov     r5,#0xa0
        mov     r4,#0x0f
        lcall   elapsed
        mov     a,r7
        jnz     l_5dc8
        ljmp    l_5c91
l_5dc8:
        mov     dptr,#0x04c6
        movx    a,@dptr
        mov     r7,a
        lcall   f_93df
l_5dd0:
        mov     dptr,#0x0be5
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        ljmp    l_5c91
l_5dd9:
        mov     r7,#0x01
        lcall   f_907f
        lcall   f_de47
        lcall   f_ab9d
        lcall   f_de3a
        mov     dptr,#0x04c6
        movx    a,@dptr
        mov     r7,a
        xrl     a,#0x01
        jz      l_5df3
        ljmp    l_5c91
l_5df3:
        lcall   f_93df
        mov     dptr,#0x0be5
        mov     a,#0x02
        movx    @dptr,a
        ljmp    l_5c91
l_5dff:
        clr     a
        mov     dptr,#0x0be5
        movx    @dptr,a
        ljmp    l_5c91

; レジスターの初期設定。
        .org    0x5e07
hw_init:
        mov     r3,#0x01
        mov     r2,#0x04
        mov     r1,#0xeb
        lcall   f_da1f
        mov     r5,#0x04
        mov     r7,#0x11
        lcall   f_a212
        mov     r5,#0x04
        mov     r7,#0x11
        lcall   f_a212
        mov     r5,#0x04
        mov     r7,#0x13
        lcall   f_a212
        mov     r5,#0x04
        mov     r7,#0x11
        lcall   f_a212
        mov     r5,#0x09
        mov     r7,#0xff
        lcall   f_a212
        mov     r5,#0x09
        mov     r7,#0xff
        lcall   f_a212
        mov     r5,#0x08
        mov     r7,#0xff
        lcall   f_a212
        mov     r5,#0x08
        mov     r7,#0xff
        lcall   f_a212
        mov     r5,#0x09
        clr     a
        mov     r7,a
        lcall   f_a212
        mov     r5,#0x06
        clr     a
        mov     r7,a
        lcall   f_cb8b
        mov     r5,#0x08
        mov     r7,#0xff
        lcall   f_a212
        mov     r7,#0xff
        lcall   f_deb0
        mov     r5,#0x08
        mov     r7,#0x05
        lcall   f_a212
        mov     r5,#0x08
        mov     r7,#0x05
        lcall   f_a212
        mov     r5,#0x08
        mov     r7,#0xff
        lcall   f_a212
        mov     r5,#0x08
        mov     r7,#0xff
        lcall   f_a212
        mov     r5,#0x08
        mov     r7,#0xff
        lcall   f_a212
        mov     r5,#0x02
        mov     r7,#0xff
        lcall   f_a212
        mov     r5,#0x02
        mov     r7,#0xff
        lcall   f_a212
        mov     r5,#0x01
        mov     r7,#0x16
        lcall   f_a212
        mov     r5,#0x02
        mov     r7,#0xff
        lcall   f_a212
        mov     r5,#0x01
        mov     r7,#0x02
        lcall   f_a212
        mov     r5,#0x01
        mov     r7,#0x01
        lcall   f_a212
        mov     r5,#0x02
        mov     r7,#0xff
        lcall   f_a212
        mov     r5,#0x02
        mov     r7,#0xff
        lcall   f_a212
        mov     r5,#0x02
        mov     r7,#0xff
        lcall   f_a212
        mov     r5,#0x02
        mov     r7,#0xff
        lcall   f_a212
        lcall   f_cbc2
        clr     a
        mov     dptr,#0x04ea
        movx    @dptr,a
l_5ed3:
        mov     dptr,#0x04ea
        movx    a,@dptr
        mov     r7,a
        clr     c
        subb    a,#0x04
        jnc     l_5f04
        lcall   rx_cal_rterm
        mov     dptr,#0x04ea
        movx    a,@dptr
        mov     r7,a
        clr     a
        mov     r5,a
        lcall   rx_set_hpd
        mov     dptr,#0x04ea
        movx    a,@dptr
        mov     r7,a
        lcall   f_d5c8
        mov     dptr,#0x04ea
        movx    a,@dptr
        mov     r7,a
        mov     r5,#0x01
        lcall   f_9d8d
        mov     dptr,#0x04ea
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        sjmp    l_5ed3
l_5f04:
        lcall   f_a3e2
        clr     a
        mov     r7,a
        lcall   f_cefb
        mov     dptr,#0x04df
        movx    a,@dptr
        mov     r7,a
        lcall   f_c1bd
        lcall   f_bb5c
        lcall   f_cf8f
        lcall   f_dee5
        clr     a
        mov     r7,a
        lcall   f_8943
        clr     a
        mov     r7,a
        lcall   f_c98e
        clr     a
        mov     dptr,#0x04ea
        movx    @dptr,a
l_5f2c:
        mov     dptr,#0x04ea
        movx    a,@dptr
        mov     r7,a
        clr     c
        subb    a,#0x02
        jnc     l_5f53
        lcall   f_dd37
        mov     dptr,#0x04ea
        movx    a,@dptr
        mov     r7,a
        mov     r5,#0x01
        lcall   f_d29b
        mov     dptr,#0x04ea
        movx    a,@dptr
        mov     r7,a
        lcall   tx_stop
        mov     dptr,#0x04ea
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        sjmp    l_5f2c
l_5f53:
        lcall   f_be97
        mov     dptr,#board_type
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r7,a
        mov     dptr,#tx_route
        movx    a,@dptr
        add     a,r7
        mov     r7,a
        lcall   f_8ddf
        mov     dptr,#board_type
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r7,a
        mov     dptr,#tx_route
        movx    a,@dptr
        add     a,r7
        mov     r7,a
        lcall   f_b901
        lcall   f_701d
        clr     a
        mov     r7,a
        ljmp    l_b7ca

        .org    0x5f80
f_5f80:
        mov     dptr,#0x04fd
        mov     a,#0x01
        movx    @dptr,a
        clr     a
        inc     dptr
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        mov     a,r7
        dec     a
        jnz     l_5f92
        ljmp    l_6040
l_5f92:
        inc     a
        jz      l_5f98
        ljmp    l_60eb
l_5f98:
        mov     dptr,#tx_source
        movx    a,@dptr
        add     a,#<rx_scdc
        mov     dpl,a
        clr     a
        addc    a,#>rx_scdc
        mov     dph,a
        movx    a,@dptr
        jb      acc.1,l_5fac
        ljmp    l_60eb
l_5fac:
        mov     dptr,#0xe141
        movx    a,@dptr
        anl     a,#0xfe
        movx    @dptr,a
        orl     a,#0x01
        movx    @dptr,a
        mov     dptr,#0xeb06
        movx    a,@dptr
        anl     a,#0xf7
        movx    @dptr,a
        mov     dptr,#0xeb9f
        movx    a,@dptr
        anl     a,#0xbf
        movx    @dptr,a
        mov     dptr,#0xeb09
        movx    a,@dptr
        anl     a,#0x7f
        movx    @dptr,a
        mov     dptr,#0xebd6
        movx    a,@dptr
        anl     a,#0xfe
        movx    @dptr,a
        mov     dptr,#0xeb04
        mov     a,#0xa8
        movx    @dptr,a
        mov     dptr,#0xeb9d
        mov     a,#0x21
        movx    @dptr,a
        mov     dptr,#0xeb9e
        mov     a,#0x01
        movx    @dptr,a
        mov     dptr,#0xeb9f
        mov     a,#0x84
        movx    @dptr,a
        mov     r7,#0x0a
        mov     r6,#0x00
        lcall   delay_us
        mov     dptr,#0xeb9f
        mov     a,#0x9c
        movx    @dptr,a
        clr     a
        mov     dptr,#0x04fe
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
l_5ffe:
        mov     dptr,#0xeb30
        movx    a,@dptr
        jb      acc.0,l_6029
        mov     r7,#0x64
        mov     r6,#0x00
        lcall   delay_us
        mov     dptr,#0x04ff
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        jnz     l_601a
        mov     dptr,#0x04fe
        movx    a,@dptr
        inc     a
        movx    @dptr,a
l_601a:
        clr     c
        mov     dptr,#0x04ff
        movx    a,@dptr
        subb    a,#0x96
        mov     dptr,#0x04fe
        movx    a,@dptr
        subb    a,#0x00
        jc      l_5ffe
l_6029:
        mov     dptr,#0xeb30
        movx    a,@dptr
        jnb     acc.2,l_6033
        ljmp    l_60d8
l_6033:
        mov     dptr,#0xebe0
        movx    a,@dptr
        jnb     acc.0,l_603d
        ljmp    l_60eb
l_603d:
        ljmp    l_60e6
l_6040:
        mov     dptr,#tx_source+1
        movx    a,@dptr
        add     a,#<rx_scdc
        mov     dpl,a
        clr     a
        addc    a,#>rx_scdc
        mov     dph,a
        movx    a,@dptr
        jb      acc.1,l_6054
        ljmp    l_60eb
l_6054:
        mov     dptr,#0xe144
        movx    a,@dptr
        anl     a,#0xfe
        movx    @dptr,a
        orl     a,#0x01
        movx    @dptr,a
        mov     dptr,#0xee06
        movx    a,@dptr
        anl     a,#0xf7
        movx    @dptr,a
        mov     dptr,#0xee9f
        movx    a,@dptr
        anl     a,#0xbf
        movx    @dptr,a
        mov     dptr,#0xee09
        movx    a,@dptr
        anl     a,#0x7f
        movx    @dptr,a
        mov     dptr,#0xeed6
        movx    a,@dptr
        anl     a,#0xfe
        movx    @dptr,a
        mov     dptr,#0xee04
        mov     a,#0xa8
        movx    @dptr,a
        mov     dptr,#0xee9d
        mov     a,#0x21
        movx    @dptr,a
        mov     dptr,#0xee9e
        mov     a,#0x01
        movx    @dptr,a
        mov     dptr,#0xee9f
        mov     a,#0x84
        movx    @dptr,a
        mov     r7,#0x0a
        mov     r6,#0x00
        lcall   delay_us
        mov     dptr,#0xee9f
        mov     a,#0x9c
        movx    @dptr,a
        clr     a
        mov     dptr,#0x04fe
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
l_60a6:
        mov     dptr,#0xee30
        movx    a,@dptr
        jb      acc.0,l_60d1
        mov     r7,#0x64
        mov     r6,#0x00
        lcall   delay_us
        mov     dptr,#0x04ff
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        jnz     l_60c2
        mov     dptr,#0x04fe
        movx    a,@dptr
        inc     a
        movx    @dptr,a
l_60c2:
        clr     c
        mov     dptr,#0x04ff
        movx    a,@dptr
        subb    a,#0x96
        mov     dptr,#0x04fe
        movx    a,@dptr
        subb    a,#0x00
        jc      l_60a6
l_60d1:
        mov     dptr,#0xee30
        movx    a,@dptr
        jnb     acc.2,l_60df
l_60d8:
        clr     a
        mov     dptr,#0x04fd
        movx    @dptr,a
        mov     r7,a
        ret
l_60df:
        mov     dptr,#0xeee0
        movx    a,@dptr
        jb      acc.0,l_60eb
l_60e6:
        clr     a
        mov     dptr,#0x04fd
        movx    @dptr,a
l_60eb:
        mov     dptr,#0x04fd
        movx    a,@dptr
        mov     r7,a
        ret

        .org    0x60f1
f_60f1:
        mov     dptr,#0x050b
        mov     a,#0x03
        movx    @dptr,a
        mov     r0,#0x0d
        mov     r4,#0x05
        mov     r5,#0x01
        mov     r3,#0xff
        mov     r2,#>t_ace3
        mov     r1,#<t_ace3
        mov     r6,#0x00
        mov     r7,a
        lcall   c51_copy
        clr     a
        mov     dptr,#0x050c
        movx    @dptr,a
l_610e:
        mov     dptr,#0x084a
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x050c
        movx    a,@dptr
        mov     r6,a
        clr     c
        subb    a,r7
        jc      l_611f
        ljmp    l_625f
l_611f:
        mov     a,#0x4b
        add     a,r6
        mov     dpl,a
        clr     a
        addc    a,#0x08
        mov     dph,a
        movx    a,@dptr
        xrl     a,#0x01
        jz      l_6131
        ljmp    l_6256
l_6131:
        mov     a,#0x69
        add     a,r6
        mov     dpl,a
        clr     a
        addc    a,#0x08
        mov     dph,a
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x050b
        movx    a,@dptr
        mov     r6,a
        mov     a,r7
        mov     b,r6
        div     ab
        mov     dptr,#0x0514
        movx    @dptr,a
        clr     a
        mov     dptr,#0x0510
        movx    @dptr,a
l_614f:
        mov     dptr,#0x0514
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0510
        movx    a,@dptr
        mov     r6,a
        clr     c
        subb    a,r7
        jc      l_6160
        ljmp    l_6256
l_6160:
        mov     dptr,#0x050b
        movx    a,@dptr
        mov     r7,a
        mov     a,r6
        mov     b,r7
        mul     ab
        mov     r7,a
        inc     dptr
        movx    a,@dptr
        add     a,#<0x085a
        mov     dpl,a
        clr     a
        addc    a,#>0x085a
        mov     dph,a
        movx    a,@dptr
        add     a,r7
        mov     dptr,#0x0515
        movx    @dptr,a
        movx    a,@dptr
        add     a,#<0x074a
        mov     dpl,a
        clr     a
        addc    a,#>0x074a
        mov     dph,a
        movx    a,@dptr
        mov     r6,a
        anl     a,#0x78
        rrc     a
        rrc     a
        rrc     a
        anl     a,#0x1f
        mov     r7,a
        mov     dptr,#0x0511
        movx    @dptr,a
        mov     a,r6
        anl     a,#0x07
        inc     dptr
        movx    @dptr,a
        clr     a
        mov     dptr,#0x0516
        movx    @dptr,a
        mov     r3,#0x01
        mov     r2,#0x05
        mov     r1,#0x13
        lcall   f_a171
        mov     a,r7
        jnz     l_61ac
        ljmp    l_623a
l_61ac:
        mov     dptr,#0x0511
        movx    a,@dptr
        cjne    a,#0x0f,l_61b3
l_61b3:
        jnc     l_61f3
        mov     dptr,#jt_61bc
        mov     r0,a
        add     a,r0
        add     a,r0
        jmp     @a+dptr
jt_61bc:
        ljmp    l_61e9
        ljmp    l_61f9
        ljmp    l_61f9
        ljmp    l_61f9
        ljmp    l_61eb
        ljmp    l_61f9
        ljmp    l_61f9
        ljmp    l_61f9
        ljmp    l_61f9
        ljmp    l_61ed
        ljmp    l_61f9
        ljmp    l_61f9
        ljmp    l_61f9
        ljmp    l_61ef
        ljmp    l_61f1
l_61e9:
        sjmp    l_61f3
l_61eb:
        sjmp    l_61f3
l_61ed:
        sjmp    l_61f3
l_61ef:
        sjmp    l_61f3
l_61f1:
        sjmp    l_61f3
l_61f3:
        mov     dptr,#0x0516
        mov     a,#0x01
        movx    @dptr,a
l_61f9:
        mov     dptr,#0x0516
        movx    a,@dptr
        cjne    a,#0x01,l_6202
        sjmp    l_623a
l_6202:
        mov     dptr,#0x0513
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0512
        movx    a,@dptr
        mov     r6,a
        clr     c
        subb    a,r7
        jnc     l_6214
        mov     r7,ar6
        sjmp    l_6214
l_6214:
        mov     dptr,#0x0512
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0x0515
        movx    a,@dptr
        mov     r6,a
        add     a,#<0x074a
        mov     dpl,a
        clr     a
        addc    a,#>0x074a
        mov     dph,a
        movx    a,@dptr
        anl     a,#0xf8
        movx    @dptr,a
        mov     a,#0x4a
        add     a,r6
        mov     dpl,a
        clr     a
        addc    a,#0x07
        mov     dph,a
        movx    a,@dptr
        orl     a,r7
        movx    @dptr,a
        sjmp    l_624d
l_623a:
        mov     dptr,#0x0515
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x050b
        movx    a,@dptr
        mov     r5,a
        mov     r3,#0x01
        mov     r2,#0x05
        mov     r1,#0x0d
        lcall   f_c648
l_624d:
        mov     dptr,#0x0510
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        ljmp    l_614f
l_6256:
        mov     dptr,#0x050c
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        ljmp    l_610e
l_625f:
        ret

        .org    0x6260
f_6260:
        mov     dptr,#0x0500
        mov     a,#0xff
        movx    @dptr,a
        clr     a
        inc     dptr
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        mov     a,r7
        dec     a
        jnz     l_6272
        ljmp    l_6320
l_6272:
        inc     a
        jz      l_6278
        ljmp    l_63c7
l_6278:
        mov     dptr,#0xe141
        movx    a,@dptr
        anl     a,#0xfe
        movx    @dptr,a
        orl     a,#0x01
        movx    @dptr,a
        mov     dptr,#0xeb06
        movx    a,@dptr
        anl     a,#0xf7
        movx    @dptr,a
        mov     dptr,#0xeb9f
        movx    a,@dptr
        anl     a,#0xbf
        movx    @dptr,a
        mov     dptr,#0xeb09
        movx    a,@dptr
        anl     a,#0x7f
        movx    @dptr,a
        mov     dptr,#0xebd6
        movx    a,@dptr
        anl     a,#0xfe
        movx    @dptr,a
        mov     dptr,#0xeb04
        mov     a,#0xa8
        movx    @dptr,a
        mov     dptr,#0xeb9d
        mov     a,#0x20
        movx    @dptr,a
        mov     dptr,#0xeb9e
        mov     a,#0x01
        movx    @dptr,a
        mov     dptr,#0xeb9f
        mov     a,#0x84
        movx    @dptr,a
        mov     r7,#0x0a
        mov     r6,#0x00
        lcall   delay_us
        mov     dptr,#0xeb9f
        mov     a,#0x9c
        movx    @dptr,a
        clr     a
        mov     dptr,#0x0501
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
l_62ca:
        mov     dptr,#0xeb30
        movx    a,@dptr
        jb      acc.0,l_62f5
        mov     r7,#0x64
        mov     r6,#0x00
        lcall   delay_us
        mov     dptr,#0x0502
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        jnz     l_62e6
        mov     dptr,#0x0501
        movx    a,@dptr
        inc     a
        movx    @dptr,a
l_62e6:
        clr     c
        mov     dptr,#0x0502
        movx    a,@dptr
        subb    a,#0x96
        mov     dptr,#0x0501
        movx    a,@dptr
        subb    a,#0x00
        jc      l_62ca
l_62f5:
        mov     dptr,#0xeb30
        movx    a,@dptr
        jnb     acc.2,l_62ff
        ljmp    l_63a4
l_62ff:
        mov     dptr,#0xebe0
        movx    a,@dptr
        mov     dptr,#0x0500
        movx    @dptr,a
        jnz     l_630c
        ljmp    l_63c7
l_630c:
        movx    a,@dptr
        mov     r7,a
        xrl     a,#0x03
        jnz     l_6315
        ljmp    l_63c7
l_6315:
        mov     a,r7
        xrl     a,#0x01
        jnz     l_631d
        ljmp    l_63c7
l_631d:
        ljmp    l_63c1
l_6320:
        mov     dptr,#0xe144
        movx    a,@dptr
        anl     a,#0xfe
        movx    @dptr,a
        orl     a,#0x01
        movx    @dptr,a
        mov     dptr,#0xee06
        movx    a,@dptr
        anl     a,#0xf7
        movx    @dptr,a
        mov     dptr,#0xee9f
        movx    a,@dptr
        anl     a,#0xbf
        movx    @dptr,a
        mov     dptr,#0xee09
        movx    a,@dptr
        anl     a,#0x7f
        movx    @dptr,a
        mov     dptr,#0xeed6
        movx    a,@dptr
        anl     a,#0xfe
        movx    @dptr,a
        mov     dptr,#0xee04
        mov     a,#0xa8
        movx    @dptr,a
        mov     dptr,#0xee9d
        mov     a,#0x20
        movx    @dptr,a
        mov     dptr,#0xee9e
        mov     a,#0x01
        movx    @dptr,a
        mov     dptr,#0xee9f
        mov     a,#0x84
        movx    @dptr,a
        mov     r7,#0x0a
        mov     r6,#0x00
        lcall   delay_us
        mov     dptr,#0xee9f
        mov     a,#0x9c
        movx    @dptr,a
        clr     a
        mov     dptr,#0x0501
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
l_6372:
        mov     dptr,#0xee30
        movx    a,@dptr
        jb      acc.0,l_639d
        mov     r7,#0x64
        mov     r6,#0x00
        lcall   delay_us
        mov     dptr,#0x0502
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        jnz     l_638e
        mov     dptr,#0x0501
        movx    a,@dptr
        inc     a
        movx    @dptr,a
l_638e:
        clr     c
        mov     dptr,#0x0502
        movx    a,@dptr
        subb    a,#0x96
        mov     dptr,#0x0501
        movx    a,@dptr
        subb    a,#0x00
        jc      l_6372
l_639d:
        mov     dptr,#0xee30
        movx    a,@dptr
        jnb     acc.2,l_63ac
l_63a4:
        mov     dptr,#0x0500
        mov     a,#0xff
        movx    @dptr,a
        mov     r7,a
        ret
l_63ac:
        mov     dptr,#0xeee0
        movx    a,@dptr
        mov     dptr,#0x0500
        movx    @dptr,a
        jz      l_63c7
        movx    a,@dptr
        mov     r7,a
        xrl     a,#0x03
        jz      l_63c7
        mov     a,r7
        xrl     a,#0x01
        jz      l_63c7
l_63c1:
        mov     dptr,#0x0500
        mov     a,#0xff
        movx    @dptr,a
l_63c7:
        mov     dptr,#0x0500
        movx    a,@dptr
        mov     r7,a
        ret

        .org    0x63cd
f_63cd:
        mov     dptr,#0x0505
        mov     a,r7
        movx    @dptr,a
        inc     dptr
        mov     a,r3
        movx    @dptr,a
        inc     dptr
        mov     a,r2
        movx    @dptr,a
        inc     dptr
        mov     a,r1
        movx    @dptr,a
        clr     a
        mov     dptr,#0x050a
        movx    @dptr,a
l_63e0:
        mov     dptr,#0x0505
        movx    a,@dptr
        mov     r7,a
        mov     b,#0x2e
        mul     ab
        add     a,#<0x084a
        mov     dpl,a
        clr     a
        addc    a,#>0x084a
        mov     dph,a
        movx    a,@dptr
        mov     r6,a
        mov     dptr,#0x050a
        movx    a,@dptr
        mov     r5,a
        clr     c
        subb    a,r6
        jc      l_6400
        ljmp    l_6536
l_6400:
        mov     a,r7
        mov     b,#0x2e
        mul     ab
        add     a,#<0x084b
        mov     dpl,a
        clr     a
        addc    a,#>0x084b
        mov     dph,a
        mov     a,dpl
        add     a,r5
        mov     dpl,a
        clr     a
        addc    a,dph
        mov     dph,a
        movx    a,@dptr
        xrl     a,#0x03
        jz      l_6420
        ljmp    l_652d
l_6420:
        mov     dptr,#0x050a
        movx    a,@dptr
        mov     r6,a
        mov     dptr,#0x0505
        movx    a,@dptr
        mov     b,#0x2e
        mul     ab
        add     a,#<0x0869
        mov     dpl,a
        clr     a
        addc    a,#>0x0869
        mov     dph,a
        mov     a,dpl
        add     a,r6
        mov     dpl,a
        clr     a
        addc    a,dph
        mov     dph,a
        movx    a,@dptr
        clr     c
        subb    a,#0x05
        jnc     l_6449
        ljmp    l_652d
l_6449:
        mov     dptr,#0x0505
        lcall   f_9896
        lcall   c51_lcase
        .db     >l_645c,<l_645c,0x00,0x03,0x0c,0x00
        .db     0x00,0x00,>l_652d,<l_652d
l_645c:
        mov     dptr,#0x050a
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0505
        movx    a,@dptr
        mov     r6,a
        mov     b,#0x2e
        mul     ab
        add     a,#<0x085a
        mov     dpl,a
        clr     a
        addc    a,#>0x085a
        mov     dph,a
        mov     a,dpl
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,dph
        mov     dph,a
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0509
        movx    a,@dptr
        jnz     l_64df
        mov     a,r6
        mov     b,#0x80
        mul     ab
        add     a,#<0x074d
        mov     dpl,a
        clr     a
        addc    a,#>0x074d
        mov     dph,a
        mov     a,dpl
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,dph
        mov     dph,a
        movx    a,@dptr
        mov     r6,a
        mov     dptr,#0x0506
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     a,r6
        lcall   f_0ce3
        mov     dptr,#0x0505
        movx    a,@dptr
        mov     b,#0x80
        mul     ab
        add     a,#<0x074e
        mov     dpl,a
        clr     a
        addc    a,#>0x074e
        mov     dph,a
        mov     a,dpl
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,dph
        mov     dph,a
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0506
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x0001
        mov     a,r7
        lcall   c51_cstoptr
        sjmp    l_652d
l_64df:
        mov     dptr,#0x0506
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        lcall   c51_cldptr
        mov     r6,a
        mov     dptr,#0x0505
        movx    a,@dptr
        mov     r5,a
        mov     b,#0x80
        mul     ab
        add     a,#<0x074d
        mov     dpl,a
        clr     a
        addc    a,#>0x074d
        mov     dph,a
        mov     a,dpl
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,dph
        mov     dph,a
        mov     a,r6
        movx    @dptr,a
        mov     dptr,#0x0001
        lcall   c51_cldoptr
        mov     r6,a
        mov     a,r5
        mov     b,#0x80
        mul     ab
        add     a,#<0x074e
        mov     dpl,a
        clr     a
        addc    a,#>0x074e
        mov     dph,a
        mov     a,dpl
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,dph
        mov     dph,a
        mov     a,r6
        movx    @dptr,a
l_652d:
        mov     dptr,#0x050a
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        ljmp    l_63e0
l_6536:
        ret

        .org    0x6537
f_6537:
        mov     dptr,#0x050f
        mov     a,#0x01
        movx    @dptr,a
        mov     r0,#0x14
        mov     r4,#0x05
        mov     r5,a
        mov     r3,#0xff
        mov     r2,#>t_ea62
        mov     r1,#<t_ea62
        mov     r6,#0x00
        mov     r7,#0x12
        lcall   c51_copy
        clr     a
        mov     r7,a
        lcall   f_ab16
        mov     r7,#0x01
        lcall   f_ab16
        clr     a
        mov     dptr,#0x050f
        movx    @dptr,a
l_655e:
        mov     dptr,#0x050f
        movx    a,@dptr
        mov     r5,a
        clr     c
        subb    a,#0x04
        jc      l_656b
        ljmp    l_669c
l_656b:
        mov     dptr,#0x053b
        mov     a,#0x01
        movx    @dptr,a
        inc     dptr
        mov     a,#0x05
        movx    @dptr,a
        inc     dptr
        mov     a,#0x12
        movx    @dptr,a
        mov     r3,#0x01
        mov     r2,#0x05
        mov     r1,#0x10
        clr     a
        mov     r7,a
        lcall   f_8468
        mov     dptr,#0x050f
        movx    a,@dptr
        mov     r5,a
        mov     dptr,#0x053b
        mov     a,#0x01
        movx    @dptr,a
        inc     dptr
        mov     a,#0x05
        movx    @dptr,a
        inc     dptr
        mov     a,#0x13
        movx    @dptr,a
        mov     r3,#0x01
        mov     r2,#0x05
        mov     r1,#0x11
        mov     r7,#0x01
        lcall   f_8468
        mov     dptr,#0x0510
        movx    a,@dptr
        jz      l_65ab
        ljmp    l_6674
l_65ab:
        inc     dptr
        movx    a,@dptr
        jz      l_65b2
        ljmp    l_6674
l_65b2:
        mov     dptr,#0x050f
        movx    a,@dptr
        mov     r5,a
        mov     dptr,#0x052c
        mov     a,#0x01
        movx    @dptr,a
        inc     dptr
        mov     a,#0x05
        movx    @dptr,a
        inc     dptr
        mov     a,#0x0b
        movx    @dptr,a
        clr     a
        mov     r3,a
        mov     r7,a
        lcall   f_1006
        mov     dptr,#0x050f
        movx    a,@dptr
        mov     r5,a
        mov     dptr,#0x052c
        mov     a,#0x01
        movx    @dptr,a
        inc     dptr
        mov     a,#0x05
        movx    @dptr,a
        inc     dptr
        mov     a,#0x0d
        movx    @dptr,a
        clr     a
        mov     r3,a
        mov     r7,#0x01
        lcall   f_1006
        mov     dptr,#0x050d
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        setb    c
        mov     dptr,#0x050c
        movx    a,@dptr
        subb    a,r7
        mov     dptr,#0x050b
        movx    a,@dptr
        subb    a,r6
        jc      l_65fc
        sjmp    l_665c
l_65fc:
        mov     dptr,#0x050d
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x050b
        movx    a,@dptr
        xrl     a,r6
        jnz     l_660e
        inc     dptr
        movx    a,@dptr
        xrl     a,r7
l_660e:
        jz      l_6613
        ljmp    l_6693
l_6613:
        mov     dptr,#0x050f
        movx    a,@dptr
        mov     r5,a
        mov     dptr,#0x052c
        mov     a,#0x01
        movx    @dptr,a
        inc     dptr
        mov     a,#0x05
        movx    @dptr,a
        inc     dptr
        mov     a,#0x0b
        movx    @dptr,a
        mov     r3,#0x01
        clr     a
        mov     r7,a
        lcall   f_1006
        mov     dptr,#0x050f
        movx    a,@dptr
        mov     r5,a
        mov     dptr,#0x052c
        mov     a,#0x01
        movx    @dptr,a
        inc     dptr
        mov     a,#0x05
        movx    @dptr,a
        inc     dptr
        mov     a,#0x0d
        movx    @dptr,a
        mov     r3,#0x01
        mov     r7,#0x01
        lcall   f_1006
        mov     dptr,#0x050d
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        setb    c
        mov     dptr,#0x050c
        movx    a,@dptr
        subb    a,r7
        mov     dptr,#0x050b
        movx    a,@dptr
        subb    a,r6
        jc      l_6693
l_665c:
        mov     dptr,#0x050f
        movx    a,@dptr
        mov     b,#0x12
        mul     ab
        add     a,#0x60
        mov     r1,a
        mov     a,#0x09
        addc    a,b
        mov     r2,a
        mov     r3,#0x01
        mov     dptr,#0x0526
        mov     a,r3
        sjmp    l_6684
l_6674:
        mov     dptr,#0x0510
        movx    a,@dptr
        jnz     l_6693
        mov     r3,#0x01
        mov     r2,#0x05
        mov     r1,#0x14
        mov     dptr,#0x0526
        inc     a
l_6684:
        movx    @dptr,a
        inc     dptr
        mov     a,r2
        movx    @dptr,a
        inc     dptr
        mov     a,r1
        movx    @dptr,a
        mov     dptr,#0x050f
        movx    a,@dptr
        mov     r7,a
        lcall   f_c032
l_6693:
        mov     dptr,#0x050f
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        ljmp    l_655e
l_669c:
        ret

        .org    0x669d
f_669d:
        mov     r3,#0x01
        mov     r2,#0x05
        mov     r1,#0x0b
        clr     a
        mov     r7,a

        .org    0x66a5
f_66a5:
        mov     dptr,#0x0512
        mov     a,r7
        movx    @dptr,a
        inc     dptr
        mov     a,r5
        movx    @dptr,a
        inc     dptr
        mov     a,r3
        movx    @dptr,a
        inc     dptr
        mov     a,r2
        movx    @dptr,a
        inc     dptr
        mov     a,r1
        movx    @dptr,a
        clr     a
        inc     dptr
        movx    @dptr,a
        mov     dptr,#0x051e
        movx    @dptr,a
        mov     dptr,#0x051a
        movx    @dptr,a
l_66c1:
        mov     dptr,#0x051a
        movx    a,@dptr
        mov     r5,a
        clr     c
        subb    a,#0x04
        jc      l_66ce
        ljmp    l_67f7
l_66ce:
        mov     dptr,#0x0512
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x053b
        mov     a,#0x01
        movx    @dptr,a
        inc     dptr
        mov     a,#0x05
        movx    @dptr,a
        inc     dptr
        mov     a,#0x19
        movx    @dptr,a
        mov     r3,#0x01
        mov     r2,#0x05
        mov     r1,#0x18
        lcall   f_8468
        mov     dptr,#0x0518
        movx    a,@dptr
        xrl     a,#0x01
        jz      l_66f5
        ljmp    l_67ee
l_66f5:
        inc     dptr
        movx    a,@dptr
        xrl     a,#0xfd
        jz      l_66fe
        ljmp    l_67ee
l_66fe:
        mov     dptr,#0x0517
        inc     a
        movx    @dptr,a
        mov     dptr,#0x0512
        movx    a,@dptr
        mov     b,#0x80
        mul     ab
        add     a,#0xe0
        mov     r1,a
        mov     a,#0x08
        addc    a,b
        mov     r2,a
        mov     dptr,#0x051a
        movx    a,@dptr
        mov     b,#0x12
        mul     ab
        add     a,r1
        mov     r1,a
        mov     a,r2
        addc    a,b
        mov     r2,a
        inc     dptr
        mov     a,#0x01
        movx    @dptr,a
        inc     dptr
        mov     a,r2
        movx    @dptr,a
        inc     dptr
        mov     a,r1
        movx    @dptr,a
        mov     dptr,#0x0513
        movx    a,@dptr
        dec     a
        jz      l_6764
        dec     a
        jz      l_6783
        dec     a
        jz      l_67a2
        dec     a
        jnz     l_673e
        ljmp    l_67c1
l_673e:
        add     a,#0x04
        jz      l_6745
        ljmp    l_67f7
l_6745:
        mov     dptr,#0x051b
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x0004
        lcall   c51_cldoptr
        jnb     acc.0,l_675f
        mov     dptr,#0x051e
        mov     a,#0xff
        movx    @dptr,a
l_675f:
        mov     dptr,#0x0005
        sjmp    l_67cf
l_6764:
        mov     dptr,#0x051b
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x0004
        lcall   c51_cldoptr
        jnb     acc.1,l_677e
        mov     dptr,#0x051e
        mov     a,#0xff
        movx    @dptr,a
l_677e:
        mov     dptr,#0x0006
        sjmp    l_67cf
l_6783:
        mov     dptr,#0x051b
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x0004
        lcall   c51_cldoptr
        jnb     acc.2,l_679d
        mov     dptr,#0x051e
        mov     a,#0xff
        movx    @dptr,a
l_679d:
        mov     dptr,#0x0007
        sjmp    l_67cf
l_67a2:
        mov     dptr,#0x051b
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x0004
        lcall   c51_cldoptr
        jnb     acc.3,l_67bc
        mov     dptr,#0x051e
        mov     a,#0xff
        movx    @dptr,a
l_67bc:
        mov     dptr,#0x0008
        sjmp    l_67cf
l_67c1:
        mov     dptr,#0x051b
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x0009
l_67cf:
        lcall   c51_cldoptr
        mov     r7,a
        mov     dptr,#0x051e
        movx    a,@dptr
        add     a,r7
        mov     r7,a
        clr     a
        rlc     a
        mov     r1,a
        mov     dptr,#0x0514
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        xch     a,r1
        mov     b,r7
        lcall   f_0d94
        sjmp    l_67f7
l_67ee:
        mov     dptr,#0x051a
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        ljmp    l_66c1
l_67f7:
        mov     dptr,#0x0517
        movx    a,@dptr
        mov     r7,a
        ret

; 受信ポートの状態を1つ進める。メインループから毎回呼ばれ、2つのポートを交互に処理する。
; rx_state: 0=PCの5V待ち、1=信号待ち、2=HPDを下げている、3=映像あり。
        .org    0x67fd
rx_stage:
        clr     a
        mov     dptr,#0x04ea
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        mov     dptr,#rx_index
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        movx    a,@dptr
        anl     a,#0x01
        movx    @dptr,a
        movx    a,@dptr
        add     a,#<tx_source
        mov     dpl,a
        clr     a
        addc    a,#>tx_source
        mov     dph,a
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x04ea
        movx    @dptr,a
        mov     r3,#0x01
        mov     r2,#>rx_state
        mov     r1,#<rx_state
        lcall   rx_check_5v
        mov     dptr,#0x04ea
        movx    a,@dptr
        mov     r7,a
        add     a,#<rx_state
        mov     dpl,a
        clr     a
        addc    a,#>rx_state
        mov     dph,a
        movx    a,@dptr
        xrl     a,#0x02
        jnz     l_686d                  ; 状態2(HPDを下げている)以外なら次へ
        mov     r5,a
        lcall   rx_hpd_low              ; 待ち終わるまではここで戻る
        mov     a,r7
        jnz     l_6844
        ljmp    l_695b
l_6844:
        mov     dptr,#0x04ea
        movx    a,@dptr
        mov     r7,a
        add     a,acc
        add     a,#<rx_retry
        mov     dpl,a
        clr     a
        addc    a,#>rx_retry
        mov     dph,a
        clr     a
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        mov     a,#0xc7
        add     a,r7
        lcall   rx_idle_rearm
        mov     r3,#0xff
        mov     r2,#>s_6d4f
        mov     r1,#<s_6d4f             ; "RX%bxStage=HL"
        mov     dptr,#0x04ea
        movx    a,@dptr
        mov     dptr,#0x0721
        sjmp    l_68cc
l_686d:
        mov     dptr,#0x04ea
        movx    a,@dptr
        mov     r7,a
        add     a,#<rx_state
        mov     dpl,a
        clr     a
        addc    a,#>rx_state
        mov     dph,a
        movx    a,@dptr
        xrl     a,#0x01
        jz      l_6883                  ; 状態1(信号待ち)以外なら次へ
        ljmp    l_6941
l_6883:
        mov     r5,a
        lcall   rx_detect               ; 戻り値は理由コード(rx_detectを参照)
        mov     dptr,#0x04eb
        mov     a,r7
        movx    @dptr,a
        jz      l_6891                  ; 0=処理中なら何もしない
        cjne    a,#0x03,l_6894          ; 3=クロックがない: 失敗には数えない
l_6891:
        ljmp    rx_idle_count
l_6894:
        movx    a,@dptr
        xrl     a,#0x01
        jnz     l_68d0                  ; 1=映像を確定
        mov     dptr,#0x04ea
        movx    a,@dptr
        mov     r7,a
        lcall   rx_idle_video
        mov     dptr,#0x04ea
        movx    a,@dptr
        mov     r7,a
        add     a,#<rx_state
        mov     dpl,a
        clr     a
        addc    a,#>rx_state
        mov     dph,a
        mov     a,#0x03                 ; 状態3(映像あり)へ
        movx    @dptr,a
        mov     a,r7
        add     a,acc
        add     a,#<rx_retry
        mov     dpl,a
        clr     a
        addc    a,#>rx_retry
        mov     dph,a
        clr     a
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        mov     r3,#0xff
        mov     r2,#>s_6d5f
        mov     r1,#<s_6d5f             ; "RX%bxStage=LH"
        mov     dptr,#0x0721
        mov     a,r7
l_68cc:
        movx    @dptr,a
        ljmp    printf
l_68d0:
        mov     dptr,#0x04eb
        movx    a,@dptr
        clr     c
        subb    a,#0x05
        jnc     l_692d                  ; 5以上ならすぐHPDを下げる
        mov     dptr,#0x04ea
        movx    a,@dptr
        mov     r7,a
        add     a,acc
        add     a,#<rx_retry
        mov     dpl,a
        clr     a
        addc    a,#>rx_retry
        mov     dph,a
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        clr     c
        subb    a,#0xc8                 ; 200回続いたら時間切れ
        mov     a,r4
        subb    a,#0x00
        jnc     l_6908
        mov     a,r7
        add     a,acc
        add     a,#<rx_retry
        mov     dpl,a
        clr     a
        addc    a,#>rx_retry
        mov     dph,a
        clr     a
        mov     b,#0x01
        ljmp    c51_iildx
l_6908:
        lcall   rx_hpd_low_start        ; HPDを下げてやり直す
        mov     dptr,#0x04ea
        movx    a,@dptr
        mov     r7,a
        add     a,#<rx_state
        mov     dpl,a
        clr     a
        addc    a,#>rx_state
        mov     dph,a
        mov     a,#0x02
        movx    @dptr,a
        mov     a,r7
        add     a,acc
        add     a,#<rx_retry
        mov     dpl,a
        clr     a
        addc    a,#>rx_retry
        mov     dph,a
        clr     a
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        ret
l_692d:
        lcall   rx_hpd_low_start        ; HPDを下げてやり直す
        mov     dptr,#0x04ea
        movx    a,@dptr
        add     a,#<rx_state
        mov     dpl,a
        clr     a
        addc    a,#>rx_state
        mov     dph,a
        mov     a,#0x02
        movx    @dptr,a
        ret
l_6941:
        mov     dptr,#0x04ea
        movx    a,@dptr
        mov     r7,a
        add     a,#<rx_state
        mov     dpl,a
        clr     a
        addc    a,#>rx_state
        mov     dph,a
        movx    a,@dptr
        cjne    a,#0x03,l_695b          ; 状態3(映像あり)なら消失を見張る
        lcall   rx_watch_mode
        mov     r7,#0x01
        lcall   f_cb1d
l_695b:
        ret

; I2C側から渡されたデータをフラッシュに書く。
        .org    0x695c
host_flash:
        mov     dptr,#0x04f3
        mov     a,r7
        movx    @dptr,a
        clr     a
        inc     dptr
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        mov     r0,#0xf6
        mov     r4,#0x04
        mov     r5,#0x01
        mov     r3,#0xff
        mov     r2,#>t_ba12
        mov     r1,#<t_ba12
        mov     r6,a
        mov     r7,#0x20
        lcall   c51_copy
        mov     dptr,#0x04f3
        movx    a,@dptr
        cjne    a,#0x01,l_6999
        clr     a
        inc     dptr
        movx    @dptr,a
        mov     dptr,#tick
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0b8b
        lcall   c51_lstxdata
        mov     r7,#0x00
        ret
l_6999:
        mov     r3,#0x01
        mov     r2,#0x0b
        mov     r1,#0x8b
        mov     r5,#0x04
        mov     r4,#0x00
        lcall   elapsed
        mov     a,r7
        jnz     l_69ac
        ljmp    l_6ab5
l_69ac:
        mov     dptr,#0xe0df
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0b8a
        movx    a,@dptr
        xrl     a,r7
        jnz     l_69bb
        ljmp    l_6aa1
l_69bb:
        mov     a,r7
        clr     c
        subb    a,#0x01
        jnc     l_69c4
        ljmp    l_6a99
l_69c4:
        mov     a,r7
        setb    c
        subb    a,#0x08
        jc      l_69cd
        ljmp    l_6a99
l_69cd:
        mov     r7,#0xbf
        mov     r6,#0xe0
        clr     a
        mov     dptr,#0x04f5
        movx    @dptr,a
l_69d6:
        mov     dptr,#0x04f5
        movx    a,@dptr
        mov     r5,a
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,r6
        mov     dph,a
        movx    a,@dptr
        mov     r4,a
        mov     a,#0xf6
        add     a,r5
        mov     dpl,a
        clr     a
        addc    a,#0x04
        mov     dph,a
        mov     a,r4
        movx    @dptr,a
        mov     dptr,#0x04f5
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        movx    a,@dptr
        cjne    a,#0x20,l_69d6
        mov     dptr,#0xe0df
        movx    a,@dptr
        cjne    a,#0x01,l_6a34
        mov     dptr,#0x0b8f
        lcall   c51_lstkxdata
        .db     0x00,0x01,0x11,0x00
        mov     dptr,#0x0b8f
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x051a
        mov     a,#0x01
        movx    @dptr,a
        lcall   f_aa8e
        mov     r7,#0xc8
        mov     r6,#0x00
        lcall   delay_ms
        mov     r3,#0xff
        mov     r2,#>s_b9cd
        mov     r1,#<s_b9cd             ; "erase flash"
        lcall   printf
        sjmp    l_6a41
l_6a34:
        mov     dptr,#0xe0df
        movx    a,@dptr
        cjne    a,#0x08,l_6a41
        mov     dptr,#0x04f4
        mov     a,#0x01
        movx    @dptr,a
l_6a41:
        mov     dptr,#0x0b8f
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     r3,#0x01
        mov     r2,#0x04
        mov     r1,#0xf6
        mov     dptr,#0x051d
        clr     a
        movx    @dptr,a
        inc     dptr
        mov     a,#0x20
        movx    @dptr,a
        lcall   f_8cf6
        mov     r3,#0xff
        mov     r2,#>s_b9db
        mov     r1,#<s_b9db             ; "write flash group%bx"
        mov     dptr,#0xe0df
        movx    a,@dptr
        mov     dptr,#0x0721
        movx    @dptr,a
        lcall   printf
        mov     dptr,#0x0b8f
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        add     a,#0x20
        mov     r7,a
        clr     a
        addc    a,r6
        mov     r6,a
        clr     a
        addc    a,r5
        mov     r5,a
        clr     a
        addc    a,r4
        mov     r4,a
        mov     dptr,#0x0b8f
        lcall   c51_lstxdata
        mov     dptr,#0xe0df
        movx    a,@dptr
        mov     dptr,#0xe080
        movx    @dptr,a
l_6a99:
        mov     dptr,#0xe0df
        movx    a,@dptr
        mov     dptr,#0x0b8a
        movx    @dptr,a
l_6aa1:
        mov     dptr,#tick
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0b8b
        lcall   c51_lstxdata
l_6ab5:
        mov     dptr,#0x04f4
        movx    a,@dptr
        mov     r7,a
        ret

; 映像ありの間、信号の異常を調べる。異常1〜5はrx_detectを途中からやり直す。
; 異常6(rx_hdcp_unstable)はHPDを下げてつなぎ直す。
        .org    0x6abb
rx_check_loss:
        mov     dptr,#0x04ec
        mov     a,r7
        movx    @dptr,a
        clr     a
        mov     dptr,#0x04ee
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        jnz     l_6ada
        mov     dptr,#0x04ec
        movx    a,@dptr
        mov     r7,a
        lcall   rx_hdcp_unstable
        mov     a,r7
        jz      l_6ada
        mov     dptr,#0x04ee
        mov     a,#0x06
        movx    @dptr,a
l_6ada:
        mov     dptr,#0x04ee
        movx    a,@dptr
        jnz     l_6b2e
        mov     dptr,#0x04ec
        movx    a,@dptr
        mov     r7,a
        lcall   f_aa06
        mov     a,r7
        jz      l_6af3
        mov     dptr,#0x04ee
        mov     a,#0x05
        movx    @dptr,a
        sjmp    l_6b2e
l_6af3:
        mov     dptr,#0x04ec
        movx    a,@dptr
        mov     r7,a
        lcall   f_c512
        mov     a,r7
        jnz     l_6b06
        mov     dptr,#0x04ee
        mov     a,#0x04
        movx    @dptr,a
        sjmp    l_6b2e
l_6b06:
        mov     dptr,#0x04ec
        movx    a,@dptr
        mov     r7,a
        clr     a
        mov     r5,a
        lcall   f_bc1d
        mov     a,r7
        jz      l_6b1b
        mov     dptr,#0x04ee
        mov     a,#0x03
        movx    @dptr,a
        sjmp    l_6b2e
l_6b1b:
        mov     dptr,#0x04ec
        movx    a,@dptr
        mov     r7,a
        clr     a
        mov     r5,a
        lcall   f_b8a1
        mov     a,r7
        jz      l_6b2e
        mov     dptr,#0x04ee
        mov     a,#0x02
        movx    @dptr,a
l_6b2e:
        mov     dptr,#0x04ee
        movx    a,@dptr
        jnz     l_6b47
        mov     dptr,#0x04ec
        movx    a,@dptr
        mov     r7,a
        clr     a
        mov     r5,a
        lcall   f_bbbd
        mov     a,r7
        jz      l_6b47
        mov     dptr,#0x04ee
        mov     a,#0x01
        movx    @dptr,a
l_6b47:
        mov     dptr,#0x04ee
        movx    a,@dptr
        mov     r7,a
        setb    c
        subb    a,#0x00
        jnc     l_6b54
        ljmp    l_6c14
l_6b54:
        mov     a,r7
        subb    a,#0x08
        jc      l_6b5c
        ljmp    l_6c14
l_6b5c:
        clr     a
        mov     dptr,#0x04ed
        movx    @dptr,a
l_6b61:
        mov     dptr,#0x04ed
        movx    a,@dptr
        mov     r7,a
        clr     c
        subb    a,#0x02
        jnc     l_6bb4
        mov     a,#<tx_source
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#>tx_source
        mov     dph,a
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x04ec
        movx    a,@dptr
        mov     r6,a
        mov     a,r7
        xrl     a,r6
        jnz     l_6bac
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        lcall   tx_stop
        mov     dptr,#0x04ed
        movx    a,@dptr
        mov     r7,a
        add     a,#<tx_state
        mov     dpl,a
        clr     a
        addc    a,#>tx_state
        mov     dph,a
        movx    a,@dptr
        jz      l_6bac
        mov     r5,#0x01
        lcall   tx_start
        mov     dptr,#0x04ed
        movx    a,@dptr
        add     a,#<tx_state
        mov     dpl,a
        clr     a
        addc    a,#>tx_state
        mov     dph,a
        mov     a,#0x03
        movx    @dptr,a
l_6bac:
        mov     dptr,#0x04ed
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        sjmp    l_6b61
l_6bb4:
        mov     dptr,#0x04ee
        movx    a,@dptr
        clr     c
        subb    a,#0x06
        mov     dptr,#0x04ec
        movx    a,@dptr
        mov     r7,a
        jnc     l_6bd9
        mov     r5,#0x02
        lcall   rx_detect
        mov     dptr,#0x04ec
        movx    a,@dptr
        add     a,#<rx_state
        mov     dpl,a
        clr     a
        addc    a,#>rx_state
        mov     dph,a
        mov     a,#0x01
        movx    @dptr,a
        sjmp    l_6bee
l_6bd9:
        mov     r5,#0x01
        lcall   rx_hpd_low
        mov     dptr,#0x04ec
        movx    a,@dptr
        add     a,#<rx_state
        mov     dpl,a
        clr     a
        addc    a,#>rx_state
        mov     dph,a
        mov     a,#0x02
        movx    @dptr,a
l_6bee:
        mov     dptr,#0x04ec
        movx    a,@dptr
        mov     r7,a
        lcall   f_c3fe
        clr     a
        mov     r7,a
        lcall   f_cb1d
        mov     r3,#0xff
        mov     r2,#>s_6c79
        mov     r1,#<s_6c79             ; "RX%bx Int%bx"
        mov     dptr,#0x04ec
        movx    a,@dptr
        mov     dptr,#0x0721
        movx    @dptr,a
        mov     dptr,#0x04ee
        movx    a,@dptr
        mov     dptr,#0x0722
        movx    @dptr,a
        lcall   printf
l_6c14:
        ret

        .org    0x6c15
s_6c15:
        .db     0x0d,0x0a
        .ascii  "F2RX%bx error count=%bx %bx | %bx %bx | %bx %bx"
        .db     0x00
s_6c47:
        .db     0x0d,0x0a
        .ascii  "F3RX%bx error count=%bx %bx | %bx %bx | %bx %bx"
        .db     0x00
s_6c79:
        .db     0x0d,0x0a
        .ascii  "RX%bx Int%bx"
        .db     0x00
s_6c88:
        .db     0x0d,0x0a
        .ascii  "RX%bx SCDC%bx"
        .db     0x00
s_6c98:
        .db     0x0d,0x0a
        .ascii  " ANACDR bandout = %.2bx"
        .db     0x00
s_6cb2:
        .db     0x0d,0x0a
        .ascii  " uci=  %bx uccount=  %bx"
        .db     0x00
s_6ccd:
        .db     0x0d,0x0a
        .ascii  " ucBandoutValuemax=%bx ucBandoutValuemin=%bx software set bandout = %bx"
        .db     0x00
s_6d17:
        .db     0x0d,0x0a
        .ascii  "RX%bx lock"
        .db     0x00
s_6d24:
        .db     0x0d,0x0a
        .ascii  "RX%bx unlock"
        .db     0x00
s_6d33:
        .db     0x0d,0x0a
        .ascii  "ANACDR EQ Fail"
        .db     0x0a
        .db     0x00
s_6d45:
        .db     0x0d,0x0a
        .ascii  "EQ Fail"
        .db     0x00
s_6d4f:
        .db     0x0d,0x0a
        .ascii  "RX%bxStage=HL"
        .db     0x00
s_6d5f:
        .db     0x0d,0x0a
        .ascii  "RX%bxStage=LH"
        .db     0x00

        .org    0x6d6f
f_6d6f:
        mov     dptr,#0x050b
        mov     a,#0x01
        movx    @dptr,a
        mov     r0,#0x0d
        mov     r4,#0x05
        mov     r5,a
        mov     r3,#0xff
        mov     r2,#>t_ad01
        mov     r1,#<t_ad01
        mov     r6,#0x00
        mov     r7,#0x03
        lcall   c51_copy
        mov     r0,#0x11
        mov     r4,#0x05
        mov     r5,#0x01
        mov     r3,#0xff
        mov     r2,#>t_ad04
        mov     r1,#<t_ad04
        mov     r6,#0x00
        mov     r7,#0x02
        lcall   c51_copy
        mov     r0,#0x13
        mov     r4,#0x05
        mov     r5,#0x01
        mov     r3,#0xff
        mov     r2,#>t_ad06
        mov     r1,#<t_ad06
        mov     r6,#0x00
        mov     r7,#0x02
        lcall   c51_copy
        mov     r0,#0x15
        mov     r4,#0x05
        mov     r5,#0x01
        mov     r3,#0xff
        mov     r2,#>t_ad08
        mov     r1,#<t_ad08
        mov     r6,#0x00
        mov     r7,#0x02
        lcall   c51_copy
        mov     dptr,#0x0561
        mov     a,#0x01
        movx    @dptr,a
        inc     dptr
        mov     a,#0x05
        movx    @dptr,a
        inc     dptr
        mov     a,#0x13
        movx    @dptr,a
        mov     r2,#0x05
        mov     r1,#0x11
        lcall   f_9ee2
        mov     dptr,#0x0561
        mov     a,#0x01
        movx    @dptr,a
        inc     dptr
        mov     a,#0x05
        movx    @dptr,a
        inc     dptr
        mov     a,#0x14
        movx    @dptr,a
        mov     r3,#0x01
        mov     r2,#0x05
        mov     r1,#0x12
        mov     r5,#0x02
        mov     r7,#0x01
        lcall   f_9ee8
        mov     dptr,#0x050b
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0513
        movx    a,@dptr
        mov     b,r7
        div     ab
        mov     dptr,#0x0515
        movx    @dptr,a
        clr     a
        mov     dptr,#0x0510
        movx    @dptr,a
l_6e05:
        mov     dptr,#0x0515
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0510
        movx    a,@dptr
        clr     c
        subb    a,r7
        jc      l_6e15
        ljmp    l_6ec7
l_6e15:
        mov     dptr,#0x0514
        movx    a,@dptr
        jnz     l_6e38
        mov     dptr,#0x050d
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        mov     dptr,#0x0511
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x050b
        movx    a,@dptr
        mov     r5,a
        mov     r3,#0x01
        mov     r2,#0x05
        mov     r1,#0x0d
        lcall   f_c648
        sjmp    l_6eb3
l_6e38:
        mov     dptr,#0x0511
        movx    a,@dptr
        add     a,#<0x074a
        mov     dpl,a
        clr     a
        addc    a,#>0x074a
        mov     dph,a
        movx    a,@dptr
        mov     dptr,#0x050c
        movx    @dptr,a
        clr     c
        subb    a,#0x81
        jc      l_6e5a
        movx    a,@dptr
        mov     r7,a
        setb    c
        subb    a,#0xc0
        jnc     l_6e5a
        mov     a,r7
        anl     a,#0x7f
        movx    @dptr,a
l_6e5a:
        mov     dptr,#0x050c
        movx    a,@dptr
        mov     r5,a
        mov     dptr,#0x0514
        movx    a,@dptr
        mov     dptr,#0x051b
        movx    @dptr,a
        inc     dptr
        mov     a,#0x01
        movx    @dptr,a
        inc     dptr
        mov     a,#0x05
        movx    @dptr,a
        inc     dptr
        mov     a,#0x17
        movx    @dptr,a
        mov     dptr,#0x0512
        movx    a,@dptr
        mov     r3,a
        mov     r7,#0x01
        lcall   f_b53f
        mov     a,r7
        jnz     l_6e9b
        mov     dptr,#0x050d
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        mov     dptr,#0x0511
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x050b
        movx    a,@dptr
        mov     r5,a
        mov     r3,#0x01
        mov     r2,#0x05
        mov     r1,#0x0d
        lcall   f_c648
l_6e9b:
        mov     dptr,#0x050c
        movx    a,@dptr
        setb    c
        subb    a,#0x74
        jc      l_6eb3
        mov     dptr,#0x0511
        movx    a,@dptr
        add     a,#<0x074a
        mov     dpl,a
        clr     a
        addc    a,#>0x074a
        mov     dph,a
        clr     a
        movx    @dptr,a
l_6eb3:
        mov     dptr,#0x050b
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0511
        movx    a,@dptr
        add     a,r7
        movx    @dptr,a
        mov     dptr,#0x0510
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        ljmp    l_6e05
l_6ec7:
        ret

; 入力ポートの組み合わせが変わっていたら切り替える。
        .org    0x6ec8
rx_select:
        clr     a
        mov     dptr,#0x04ea
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        mov     r7,a
        inc     dptr
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        mov     dptr,#0x04e1
        movx    a,@dptr
        mov     dptr,#0x04eb
        movx    @dptr,a
        mov     dptr,#0x04de
        movx    a,@dptr
        mov     dptr,#0x04ef
        movx    @dptr,a
        clr     a
        lcall   host_flash
        clr     a
        mov     r7,a
        lcall   f_907f
        lcall   f_d9ce
        mov     dptr,#tx_source         ; 入力の組み合わせが前と同じなら何もしない
        movx    a,@dptr
        add     a,acc
        add     a,acc
        mov     r7,a
        inc     dptr
        movx    a,@dptr
        add     a,r7
        mov     dptr,#0x04ea
        movx    @dptr,a
        clr     a
        mov     r7,a
        lcall   f_deec
        mov     dptr,#tx_route
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x04ea
        movx    a,@dptr
        mov     r6,a
        cjne    a,ar7,l_6f37
        mov     dptr,#0x04e1
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x04eb
        movx    a,@dptr
        cjne    a,ar7,l_6f37
        mov     dptr,#0x04de
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x04ef
        movx    a,@dptr
        xrl     a,r7
        jnz     l_6f37
        ljmp    l_701c
l_6f37:
        mov     dptr,#tx_route
        mov     a,r6
        movx    @dptr,a
        movx    a,@dptr
        mov     r5,a
        mov     dptr,#0xe082
        movx    @dptr,a
        mov     r3,#0xff
        mov     r2,#>s_deba
        mov     r1,#<s_deba             ; "sw=%ld"
        mov     dptr,#board_type
        movx    a,@dptr
        mov     b,#0x10
        mul     ab
        mov     r4,#0x00
        add     a,r5
        mov     r7,a
        mov     a,r4
        addc    a,b
        mov     r6,a
        clr     a
        mov     r5,a
        mov     dptr,#0x0721
        lcall   c51_lstxdata
        lcall   printf
        mov     r7,#0x01
        lcall   f_deec
        clr     a
        mov     r7,a
        lcall   rx_switch
        mov     dptr,#0x04e1
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x04eb
        movx    a,@dptr
        cjne    a,ar7,l_6f85
        mov     dptr,#0x04de
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x04ef
        movx    a,@dptr
        xrl     a,r7
        jz      l_6fea
l_6f85:
        clr     a
        mov     dptr,#0x04f2
        movx    @dptr,a
l_6f8a:
        mov     dptr,#0x04f2
        movx    a,@dptr
        mov     r7,a
        clr     c
        subb    a,#0x02
        jnc     l_6fc1
        lcall   tx_stop
        mov     dptr,#0x04f2
        movx    a,@dptr
        mov     r7,a
        mov     r5,#0x01
        lcall   tx_start
        mov     dptr,#0x04f2
        movx    a,@dptr
        mov     r3,a
        add     a,#<tx_state
        mov     dpl,a
        clr     a
        addc    a,#>tx_state
        mov     dph,a
        mov     a,#0x03
        movx    @dptr,a
        mov     r5,#0x01
        clr     a
        mov     r7,a
        lcall   edid_build
        mov     dptr,#0x04f2
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        sjmp    l_6f8a
l_6fc1:
        clr     a
        mov     dptr,#0x04f2
        movx    @dptr,a
l_6fc6:
        mov     dptr,#0x04f2
        movx    a,@dptr
        mov     r7,a
        clr     c
        subb    a,#0x04
        jnc     l_6fea
        mov     a,#<rx_state
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#>rx_state
        mov     dph,a
        mov     a,#0x02
        movx    @dptr,a
        mov     r5,#0x01
        lcall   rx_hpd_low
        mov     dptr,#0x04f2
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        sjmp    l_6fc6
l_6fea:
        mov     dptr,#0x04df
        movx    a,@dptr
        mov     r7,a
        lcall   f_c1bd
        clr     a
        mov     r7,a
        lcall   f_cefb
        mov     dptr,#board_type
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r7,a
        mov     dptr,#tx_route
        movx    a,@dptr
        add     a,r7
        mov     r7,a
        lcall   f_b901
        mov     dptr,#board_type
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r7,a
        mov     dptr,#tx_route
        movx    a,@dptr
        add     a,r7
        mov     r7,a
        lcall   f_8ddf
        lcall   f_701d
l_701c:
        ret

        .org    0x701d
f_701d:
        clr     a
        mov     dptr,#0x04f3
        movx    @dptr,a
l_7022:
        mov     dptr,#0x04f3
        movx    a,@dptr
        mov     r7,a
        clr     c
        subb    a,#0x04
        jnc     l_7068
        mov     a,#0xf4
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#0x04
        mov     dph,a
        clr     a
        movx    @dptr,a
        mov     r7,a
l_7039:
        mov     a,#<tx_source
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#>tx_source
        mov     dph,a
        movx    a,@dptr
        mov     r6,a
        mov     dptr,#0x04f3
        movx    a,@dptr
        mov     r5,a
        mov     a,r6
        cjne    a,ar5,l_705b
        mov     a,#0xf4
        add     a,r5
        mov     dpl,a
        clr     a
        addc    a,#0x04
        mov     dph,a
        mov     a,#0x01
        movx    @dptr,a
l_705b:
        inc     r7
        mov     a,r7
        cjne    a,#0x02,l_7039
        mov     dptr,#0x04f3
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        sjmp    l_7022
l_7068:
        clr     a
        mov     dptr,#0x04f3
        movx    @dptr,a
l_706d:
        mov     dptr,#0x04f3
        movx    a,@dptr
        mov     r7,a
        add     a,#<0x04f4
        mov     dpl,a
        clr     a
        addc    a,#>0x04f4
        mov     dph,a
        movx    a,@dptr
        mov     r5,a
        lcall   f_b211
        mov     dptr,#0x04f3
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        movx    a,@dptr
        clr     c
        subb    a,#0x04
        jc      l_706d
        clr     a
        mov     dptr,#0x04f3
        movx    @dptr,a
l_7091:
        mov     dptr,#0x04f3
        movx    a,@dptr
        mov     r7,a
        clr     c
        subb    a,#0x02
        jnc     l_70af
        mov     a,#0xf4
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#0x04
        mov     dph,a
        clr     a
        movx    @dptr,a
        mov     dptr,#0x04f3
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        sjmp    l_7091
l_70af:
        mov     dptr,#board_type
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r7,a
        mov     dptr,#tx_route
        movx    a,@dptr
        add     a,r7
        mov     r7,a
        mov     dptr,#t_e642
        movc    a,@a+dptr
        cpl     a
        jz      l_70ca
        mov     dptr,#0x04f4
        mov     a,#0x01
        movx    @dptr,a
l_70ca:
        mov     a,r7
        mov     dptr,#t_e662
        movc    a,@a+dptr
        cpl     a
        jz      l_70d8
        mov     dptr,#0x04f5
        mov     a,#0x01
        movx    @dptr,a
l_70d8:
        clr     a
        mov     dptr,#0x04f3
        movx    @dptr,a
l_70dd:
        mov     dptr,#0x04f3
        movx    a,@dptr
        mov     r7,a
        add     a,#<0x04f4
        mov     dpl,a
        clr     a
        addc    a,#>0x04f4
        mov     dph,a
        movx    a,@dptr
        mov     r5,a
        lcall   f_d5ec
        mov     dptr,#0x04f3
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        movx    a,@dptr
        clr     c
        subb    a,#0x02
        jc      l_70dd
        clr     a
        mov     dptr,#0x04f3
        movx    @dptr,a
l_7101:
        mov     dptr,#0x04f3
        movx    a,@dptr
        mov     r7,a
        clr     c
        subb    a,#0x02
        jnc     l_711f
        mov     a,#0xf4
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#0x04
        mov     dph,a
        clr     a
        movx    @dptr,a
        mov     dptr,#0x04f3
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        sjmp    l_7101
l_711f:
        mov     dptr,#board_type
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r7,a
        mov     dptr,#tx_route
        movx    a,@dptr
        add     a,r7
        mov     r7,a
        mov     dptr,#t_e6c2
        movc    a,@a+dptr
        cpl     a
        jz      l_713a
        mov     dptr,#0x04f4
        mov     a,#0x01
        movx    @dptr,a
l_713a:
        mov     a,r7
        mov     dptr,#t_e6e2
        movc    a,@a+dptr
        cpl     a
        jz      l_7148
        mov     dptr,#0x04f5
        mov     a,#0x01
        movx    @dptr,a
l_7148:
        clr     a
        mov     dptr,#0x04f3
        movx    @dptr,a
l_714d:
        mov     dptr,#0x04f3
        movx    a,@dptr
        mov     r7,a
        add     a,#<0x04f4
        mov     dpl,a
        clr     a
        addc    a,#>0x04f4
        mov     dph,a
        movx    a,@dptr
        mov     r5,a
        lcall   f_d60f
        mov     dptr,#0x04f3
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        movx    a,@dptr
        clr     c
        subb    a,#0x02
        jc      l_714d
        ret

        .org    0x716d
f_716d:
        mov     dptr,#0x0504
        clr     a
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        mov     dptr,#0x04de
        movx    a,@dptr
        mov     r7,a
        jnz     l_7189
        mov     dptr,#0x0bea
        movx    a,@dptr
        xrl     a,r7
        jz      l_7189
        clr     a
        mov     dptr,#0x04e1
        movx    @dptr,a
l_7189:
        mov     dptr,#0x04de
        movx    a,@dptr
        mov     dptr,#0x0bea
        movx    @dptr,a
        setb    c
        subb    a,#0x00
        jnc     l_7199
        ljmp    l_72bc
l_7199:
        mov     dptr,#0x04de
        movx    a,@dptr
        mov     r3,a
        add     a,#0xff
        mov     r7,a
        clr     a
        addc    a,#0xff
        mov     r6,a
        mov     r4,#0x00
        mov     r5,#0x03
        lcall   c51_uidiv
        mov     r2,ar7
        mov     a,r3
        add     a,#0xff
        mov     r7,a
        clr     a
        addc    a,#0xff
        mov     r6,a
        mov     r4,#0x00
        mov     r5,#0x03
        lcall   c51_uidiv
        mov     a,r5
        inc     a
        mov     dptr,#0x04e1
        movx    @dptr,a
        mov     r7,ar2
        mov     a,r7
        dec     a
        jz      l_71e6
        dec     a
        jz      l_71f6
        dec     a
        jz      l_7206
        dec     a
        jz      l_7216
        add     a,#0x04
        jnz     l_7224
        mov     dptr,#0x0504
        mov     a,#0xff
        movx    @dptr,a
        inc     dptr
        mov     a,#0xe0
        movx    @dptr,a
        inc     dptr
        mov     a,#0x82
        movx    @dptr,a
        sjmp    l_7224
l_71e6:
        mov     dptr,#0x0504
        mov     a,#0xff
        movx    @dptr,a
        inc     dptr
        mov     a,#0xe2
        movx    @dptr,a
        inc     dptr
        mov     a,#0x02
        movx    @dptr,a
        sjmp    l_7224
l_71f6:
        mov     dptr,#0x0504
        mov     a,#0xff
        movx    @dptr,a
        inc     dptr
        mov     a,#0xe3
        movx    @dptr,a
        inc     dptr
        mov     a,#0x02
        movx    @dptr,a
        sjmp    l_7224
l_7206:
        mov     dptr,#0x0504
        mov     a,#0xff
        movx    @dptr,a
        inc     dptr
        mov     a,#0xe4
        movx    @dptr,a
        inc     dptr
        mov     a,#0x02
        movx    @dptr,a
        sjmp    l_7224
l_7216:
        mov     dptr,#0x0504
        mov     a,#0xff
        movx    @dptr,a
        inc     dptr
        mov     a,#0xe5
        movx    @dptr,a
        inc     dptr
        mov     a,#0x02
        movx    @dptr,a
l_7224:
        mov     dptr,#0x0504
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        clr     a
        mov     dptr,#0x0511
        movx    @dptr,a
        mov     r5,a
        lcall   f_b4dc
        mov     dptr,#0x0504
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        add     a,#0x80
        mov     r1,a
        clr     a
        addc    a,r2
        mov     r2,a
        lcall   f_b4d4
        mov     dptr,#0x0504
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        add     a,#0x00
        mov     r1,a
        mov     a,r2
        addc    a,#0x01
        mov     r2,a
        mov     dptr,#0x0511
        mov     a,#0x02
        movx    @dptr,a
        clr     a
        mov     r5,a
        lcall   f_b4dc
        mov     dptr,#0x0504
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        clr     a
        mov     dptr,#0x0511
        movx    @dptr,a
        mov     r5,#0x01
        lcall   f_b4dc
        mov     dptr,#0x0504
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        add     a,#0x80
        mov     r1,a
        clr     a
        addc    a,r2
        mov     r2,a
        mov     dptr,#0x0511
        mov     a,#0x01
        movx    @dptr,a
        mov     r5,a
        lcall   f_b4dc
        mov     dptr,#0x0504
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        add     a,#0x00
        mov     r1,a
        mov     a,r2
        addc    a,#0x01
        mov     r2,a
        mov     dptr,#0x0511
        mov     a,#0x02
        movx    @dptr,a
        mov     r5,#0x01
        lcall   f_b4dc
        mov     dptr,#0x04e1
        movx    a,@dptr
        mov     r7,a
        mov     r5,#0x01
        lcall   f_b289
l_72bc:
        ret

        .org    0x72bd
f_72bd:
        mov     a,r7
        dec     a
        jz      l_7320
        dec     a
        jnz     l_72c7
        ljmp    l_736c
l_72c7:
        dec     a
        jnz     l_72cd
        ljmp    l_73b8
l_72cd:
        add     a,#0x03
        jz      l_72d4
        ljmp    l_7403
l_72d4:
        mov     a,r5
        add     a,acc
        add     a,#<s_af81              ; """
        mov     dpl,a
        clr     a
        addc    a,#>s_af81
        mov     dph,a
        clr     a
        movc    a,@a+dptr
        mov     dptr,#0xe704
        movx    @dptr,a
        mov     dptr,#0xe705
        movx    @dptr,a
        mov     dptr,#0xe706
        movx    @dptr,a
        mov     dptr,#0xe707
        mov     a,#0x02
        movx    @dptr,a
        mov     a,r5
        add     a,acc
        add     a,#<t_af82
        mov     dpl,a
        clr     a
        addc    a,#>t_af82
        mov     dph,a
        clr     a
        movc    a,@a+dptr
        mov     r7,a
        swap    a
        anl     a,#0xf0
        mov     r6,a
        mov     a,r7
        add     a,r6
        mov     dptr,#0xe708
        movx    @dptr,a
        mov     a,r5
        add     a,acc
        add     a,#<t_af82
        mov     dpl,a
        clr     a
        addc    a,#>t_af82
        mov     dph,a
        clr     a
        movc    a,@a+dptr
        mov     dptr,#0xe709
        movx    @dptr,a
        ret
l_7320:
        mov     a,r5
        add     a,acc
        add     a,#<s_af81              ; """
        mov     dpl,a
        clr     a
        addc    a,#>s_af81
        mov     dph,a
        clr     a
        movc    a,@a+dptr
        mov     dptr,#0xe714
        movx    @dptr,a
        mov     dptr,#0xe715
        movx    @dptr,a
        mov     dptr,#0xe716
        movx    @dptr,a
        mov     dptr,#0xe717
        mov     a,#0x02
        movx    @dptr,a
        mov     a,r5
        add     a,acc
        add     a,#<t_af82
        mov     dpl,a
        clr     a
        addc    a,#>t_af82
        mov     dph,a
        clr     a
        movc    a,@a+dptr
        mov     r7,a
        swap    a
        anl     a,#0xf0
        mov     r6,a
        mov     a,r7
        add     a,r6
        mov     dptr,#0xe718
        movx    @dptr,a
        mov     a,r5
        add     a,acc
        add     a,#<t_af82
        mov     dpl,a
        clr     a
        addc    a,#>t_af82
        mov     dph,a
        clr     a
        movc    a,@a+dptr
        mov     dptr,#0xe719
        movx    @dptr,a
        ret
l_736c:
        mov     a,r5
        add     a,acc
        add     a,#<s_af81              ; """
        mov     dpl,a
        clr     a
        addc    a,#>s_af81
        mov     dph,a
        clr     a
        movc    a,@a+dptr
        mov     dptr,#0xe724
        movx    @dptr,a
        mov     dptr,#0xe725
        movx    @dptr,a
        mov     dptr,#0xe726
        movx    @dptr,a
        mov     dptr,#0xe727
        mov     a,#0x02
        movx    @dptr,a
        mov     a,r5
        add     a,acc
        add     a,#<t_af82
        mov     dpl,a
        clr     a
        addc    a,#>t_af82
        mov     dph,a
        clr     a
        movc    a,@a+dptr
        mov     r7,a
        swap    a
        anl     a,#0xf0
        mov     r6,a
        mov     a,r7
        add     a,r6
        mov     dptr,#0xe728
        movx    @dptr,a
        mov     a,r5
        add     a,acc
        add     a,#<t_af82
        mov     dpl,a
        clr     a
        addc    a,#>t_af82
        mov     dph,a
        clr     a
        movc    a,@a+dptr
        mov     dptr,#0xe729
        movx    @dptr,a
        ret
l_73b8:
        mov     a,r5
        add     a,acc
        add     a,#<s_af81              ; """
        mov     dpl,a
        clr     a
        addc    a,#>s_af81
        mov     dph,a
        clr     a
        movc    a,@a+dptr
        mov     dptr,#0xe734
        movx    @dptr,a
        mov     dptr,#0xe735
        movx    @dptr,a
        mov     dptr,#0xe736
        movx    @dptr,a
        mov     dptr,#0xe737
        mov     a,#0x02
        movx    @dptr,a
        mov     a,r5
        add     a,acc
        add     a,#<t_af82
        mov     dpl,a
        clr     a
        addc    a,#>t_af82
        mov     dph,a
        clr     a
        movc    a,@a+dptr
        mov     r7,a
        swap    a
        anl     a,#0xf0
        mov     r6,a
        mov     a,r7
        add     a,r6
        mov     dptr,#0xe738
        movx    @dptr,a
        mov     a,r5
        add     a,acc
        add     a,#<t_af82
        mov     dpl,a
        clr     a
        addc    a,#>t_af82
        mov     dph,a
        clr     a
        movc    a,@a+dptr
        mov     dptr,#0xe739
        movx    @dptr,a
l_7403:
        ret

; イコライザーの設定を順に試し、データを読めるものを探す。1回に約0.1秒かかる。
        .org    0x7404
rx_eq_scan:
        mov     dptr,#0x0501
        mov     a,r7
        movx    @dptr,a
        inc     dptr
        mov     a,r5
        movx    @dptr,a
        inc     dptr
        mov     a,r3
        movx    @dptr,a
        clr     a
        inc     dptr
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        mov     r0,#0x06
        mov     r4,#0x05
        mov     r5,#0x01
        mov     r3,#0xff
        mov     r2,#>t_af97
        mov     r1,#<t_af97
        mov     r6,a
        mov     r7,#0x0b
        lcall   c51_copy
        clr     a
        mov     dptr,#0x0511
        movx    @dptr,a
        mov     dptr,#0x0501
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0503
        movx    a,@dptr
        mov     r5,a
        lcall   f_a2af
        mov     dptr,#0x0502
        movx    a,@dptr
        mov     r7,a
        lcall   f_da59
        clr     a
        mov     dptr,#0x0504
        movx    @dptr,a
l_7445:
        mov     dptr,#0x0504
        movx    a,@dptr
        mov     r5,a
        clr     c
        subb    a,#0x0b
        jc      l_7452
        ljmp    l_74e8
l_7452:
        mov     dptr,#0x0501
        movx    a,@dptr
        mov     r7,a
        lcall   f_72bd
        mov     r7,#0x02
        mov     r6,#0x00
        lcall   delay_ms
        mov     dptr,#0x0502
        movx    a,@dptr
        mov     r7,a
        lcall   f_da9e
        mov     r7,#0x05
        mov     r6,#0x00
        lcall   delay_ms
        lcall   f_b5af
        mov     dptr,#0x0504
        movx    a,@dptr
        xrl     a,r7
        jnz     l_749e
        mov     r7,#0x08
        mov     r6,a
        lcall   delay_ms
        lcall   f_b5af
        mov     dptr,#0x0504
        movx    a,@dptr
        mov     r6,a
        cjne    a,ar7,l_749e
        inc     dptr
        movx    a,@dptr
        add     a,#<0x0506
        mov     dpl,a
        clr     a
        addc    a,#>0x0506
        mov     dph,a
        mov     a,r6
        movx    @dptr,a
        mov     dptr,#0x0505
        movx    a,@dptr
        inc     a
        movx    @dptr,a
l_749e:
        mov     r3,#0xff
        mov     r2,#>s_af2e
        mov     r1,#<s_af2e             ; "RX%bxEQ=%bx %bx | %bx %bx | %bx %bx"
        mov     dptr,#0x0501
        movx    a,@dptr
        mov     dptr,#0x0524
        movx    @dptr,a
        mov     dptr,#0xf264
        movx    a,@dptr
        mov     dptr,#0x0525
        movx    @dptr,a
        mov     dptr,#0xf265
        movx    a,@dptr
        mov     dptr,#0x0526
        movx    @dptr,a
        mov     dptr,#0xf266
        movx    a,@dptr
        mov     dptr,#0x0527
        movx    @dptr,a
        mov     dptr,#0xf267
        movx    a,@dptr
        mov     dptr,#0x0528
        movx    @dptr,a
        mov     dptr,#0xf268
        movx    a,@dptr
        mov     dptr,#0x0529
        movx    @dptr,a
        mov     dptr,#0xf269
        movx    a,@dptr
        mov     dptr,#0x052a
        movx    @dptr,a
        lcall   printf_verbose
        mov     dptr,#0x0504
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        ljmp    l_7445
l_74e8:
        mov     dptr,#0x0505
        movx    a,@dptr
        mov     r6,a
        jnz     l_74f5
        mov     dptr,#0x0511
        movx    @dptr,a
        mov     r7,a
        ret
l_74f5:
        mov     dptr,#0x0501
        movx    a,@dptr
        mov     r7,a
        mov     a,r6
        clr     c
        rrc     a
        add     a,#<0x0506
        mov     dpl,a
        clr     a
        addc    a,#>0x0506
        mov     dph,a
        movx    a,@dptr
        mov     r5,a
        lcall   f_72bd
        mov     r3,#0xff
        mov     r2,#>s_af54
        mov     r1,#<s_af54             ; "RX%bx:%bx EQ %.2bx"
        mov     dptr,#0x0501
        movx    a,@dptr
        mov     dptr,#0x0721
        movx    @dptr,a
        mov     dptr,#0x0502
        movx    a,@dptr
        mov     dptr,#0x0722
        movx    @dptr,a
        mov     dptr,#0x0505
        movx    a,@dptr
        mov     r7,a
        clr     c
        rrc     a
        add     a,#<0x0506
        mov     dpl,a
        clr     a
        addc    a,#>0x0506
        mov     dph,a
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r6,a
        mov     a,r7
        add     a,r6
        mov     dptr,#0x0723
        movx    @dptr,a
        lcall   printf
        mov     dptr,#0x0511
        mov     a,#0x01
        movx    @dptr,a
        mov     dptr,#0x0511
        movx    a,@dptr
        mov     r7,a
        ret

        .org    0x754b
f_754b:
        mov     a,r7
        dec     a
        jz      l_75ae
        dec     a
        jnz     l_7555
        ljmp    l_75fa
l_7555:
        dec     a
        jnz     l_755b
        ljmp    l_7646
l_755b:
        add     a,#0x03
        jz      l_7562
        ljmp    l_7691
l_7562:
        mov     a,r5
        add     a,acc
        add     a,#<s_af81              ; """
        mov     dpl,a
        clr     a
        addc    a,#>s_af81
        mov     dph,a
        clr     a
        movc    a,@a+dptr
        mov     dptr,#0xe704
        movx    @dptr,a
        mov     dptr,#0xe705
        movx    @dptr,a
        mov     dptr,#0xe706
        movx    @dptr,a
        mov     dptr,#0xe707
        mov     a,#0x02
        movx    @dptr,a
        mov     a,r5
        add     a,acc
        add     a,#<t_af82
        mov     dpl,a
        clr     a
        addc    a,#>t_af82
        mov     dph,a
        clr     a
        movc    a,@a+dptr
        mov     r7,a
        swap    a
        anl     a,#0xf0
        mov     r6,a
        mov     a,r7
        add     a,r6
        mov     dptr,#0xe708
        movx    @dptr,a
        mov     a,r5
        add     a,acc
        add     a,#<t_af82
        mov     dpl,a
        clr     a
        addc    a,#>t_af82
        mov     dph,a
        clr     a
        movc    a,@a+dptr
        mov     dptr,#0xe709
        movx    @dptr,a
        ret
l_75ae:
        mov     a,r5
        add     a,acc
        add     a,#<s_af81              ; """
        mov     dpl,a
        clr     a
        addc    a,#>s_af81
        mov     dph,a
        clr     a
        movc    a,@a+dptr
        mov     dptr,#0xe714
        movx    @dptr,a
        mov     dptr,#0xe715
        movx    @dptr,a
        mov     dptr,#0xe716
        movx    @dptr,a
        mov     dptr,#0xe717
        mov     a,#0x02
        movx    @dptr,a
        mov     a,r5
        add     a,acc
        add     a,#<t_af82
        mov     dpl,a
        clr     a
        addc    a,#>t_af82
        mov     dph,a
        clr     a
        movc    a,@a+dptr
        mov     r7,a
        swap    a
        anl     a,#0xf0
        mov     r6,a
        mov     a,r7
        add     a,r6
        mov     dptr,#0xe718
        movx    @dptr,a
        mov     a,r5
        add     a,acc
        add     a,#<t_af82
        mov     dpl,a
        clr     a
        addc    a,#>t_af82
        mov     dph,a
        clr     a
        movc    a,@a+dptr
        mov     dptr,#0xe719
        movx    @dptr,a
        ret
l_75fa:
        mov     a,r5
        add     a,acc
        add     a,#<s_af81              ; """
        mov     dpl,a
        clr     a
        addc    a,#>s_af81
        mov     dph,a
        clr     a
        movc    a,@a+dptr
        mov     dptr,#0xe724
        movx    @dptr,a
        mov     dptr,#0xe725
        movx    @dptr,a
        mov     dptr,#0xe726
        movx    @dptr,a
        mov     dptr,#0xe727
        mov     a,#0x02
        movx    @dptr,a
        mov     a,r5
        add     a,acc
        add     a,#<t_af82
        mov     dpl,a
        clr     a
        addc    a,#>t_af82
        mov     dph,a
        clr     a
        movc    a,@a+dptr
        mov     r7,a
        swap    a
        anl     a,#0xf0
        mov     r6,a
        mov     a,r7
        add     a,r6
        mov     dptr,#0xe728
        movx    @dptr,a
        mov     a,r5
        add     a,acc
        add     a,#<t_af82
        mov     dpl,a
        clr     a
        addc    a,#>t_af82
        mov     dph,a
        clr     a
        movc    a,@a+dptr
        mov     dptr,#0xe729
        movx    @dptr,a
        ret
l_7646:
        mov     a,r5
        add     a,acc
        add     a,#<s_af81              ; """
        mov     dpl,a
        clr     a
        addc    a,#>s_af81
        mov     dph,a
        clr     a
        movc    a,@a+dptr
        mov     dptr,#0xe734
        movx    @dptr,a
        mov     dptr,#0xe735
        movx    @dptr,a
        mov     dptr,#0xe736
        movx    @dptr,a
        mov     dptr,#0xe737
        mov     a,#0x02
        movx    @dptr,a
        mov     a,r5
        add     a,acc
        add     a,#<t_af82
        mov     dpl,a
        clr     a
        addc    a,#>t_af82
        mov     dph,a
        clr     a
        movc    a,@a+dptr
        mov     r7,a
        swap    a
        anl     a,#0xf0
        mov     r6,a
        mov     a,r7
        add     a,r6
        mov     dptr,#0xe738
        movx    @dptr,a
        mov     a,r5
        add     a,acc
        add     a,#<t_af82
        mov     dpl,a
        clr     a
        addc    a,#>t_af82
        mov     dph,a
        clr     a
        movc    a,@a+dptr
        mov     dptr,#0xe739
        movx    @dptr,a
l_7691:
        ret

        .org    0x7692
f_7692:
        mov     dptr,#0x0501
        mov     a,r7
        movx    @dptr,a
        inc     dptr
        mov     a,r5
        movx    @dptr,a
        clr     a
        inc     dptr
        movx    @dptr,a
        mov     r0,#0x04
        mov     r4,#0x05
        mov     r5,#0x01
        mov     r3,#0xff
        mov     r2,#>t_a169
        mov     r1,#<t_a169
        mov     r6,a
        mov     r7,#0x04
        lcall   c51_copy
        mov     dptr,#0x0502
        movx    a,@dptr
        cjne    a,#0x01,l_76d8
        mov     dptr,#0x0501
        movx    a,@dptr
        mov     r7,a
        jnz     l_76c6
        mov     dptr,#0xf246
        movx    @dptr,a
        mov     dptr,#0x0bfc
        sjmp    l_76d2
l_76c6:
        mov     a,r7
        cjne    a,#0x01,l_76d5
        clr     a
        mov     dptr,#0xf346
        movx    @dptr,a
        mov     dptr,#0x0bfd
l_76d2:
        mov     a,#0xff
        movx    @dptr,a
l_76d5:
        ljmp    l_77d3
l_76d8:
        mov     dptr,#0x0501
        movx    a,@dptr
        dec     a
        jnz     l_76e2
        ljmp    l_7762
l_76e2:
        inc     a
        jz      l_76e8
        ljmp    l_77d3
l_76e8:
        mov     dptr,#0xf246
        mov     a,#0x03
        movx    @dptr,a
        mov     dptr,#0xf290
        movx    a,@dptr
        mov     dptr,#0x0504
        movx    @dptr,a
        mov     dptr,#0xf291
        movx    a,@dptr
        mov     dptr,#0x0505
        movx    @dptr,a
        mov     dptr,#0xf292
        movx    a,@dptr
        mov     dptr,#0x0506
        movx    @dptr,a
        mov     dptr,#0xf293
        movx    a,@dptr
        mov     dptr,#0x0507
        movx    @dptr,a
        mov     dptr,#0x0504
        movx    a,@dptr
        xrl     a,#0x03
        jz      l_7719
        ljmp    l_77d3
l_7719:
        inc     dptr
        movx    a,@dptr
        jz      l_7720
        ljmp    l_77d3
l_7720:
        inc     dptr
        movx    a,@dptr
        jz      l_7727
        ljmp    l_77d3
l_7727:
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        cjne    a,#0x01,l_7743
        mov     dptr,#0x0bfc
        movx    a,@dptr
        cjne    a,#0x10,l_773e
        clr     a
        mov     dptr,#0xf246
        movx    @dptr,a
        mov     dptr,#0x0503
        inc     a
        movx    @dptr,a
l_773e:
        mov     dptr,#0x0bfc
        sjmp    l_77b2
l_7743:
        mov     a,r7
        xrl     a,#0x10
        jz      l_774b
        ljmp    l_77d3
l_774b:
        mov     dptr,#0x0bfc
        movx    a,@dptr
        cjne    a,#0x01,l_775d
        clr     a
        mov     dptr,#0xf246
        movx    @dptr,a
        mov     dptr,#0x0503
        mov     a,#0x02
        movx    @dptr,a
l_775d:
        mov     dptr,#0x0bfc
        sjmp    l_77d0
l_7762:
        mov     dptr,#0xf346
        mov     a,#0x03
        movx    @dptr,a
        mov     dptr,#0xf390
        movx    a,@dptr
        mov     dptr,#0x0504
        movx    @dptr,a
        mov     dptr,#0xf391
        movx    a,@dptr
        mov     dptr,#0x0505
        movx    @dptr,a
        mov     dptr,#0xf392
        movx    a,@dptr
        mov     dptr,#0x0506
        movx    @dptr,a
        mov     dptr,#0xf393
        movx    a,@dptr
        mov     dptr,#0x0507
        movx    @dptr,a
        mov     dptr,#0x0504
        movx    a,@dptr
        xrl     a,#0x03
        jnz     l_77d3
        inc     dptr
        movx    a,@dptr
        jnz     l_77d3
        inc     dptr
        movx    a,@dptr
        jnz     l_77d3
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        cjne    a,#0x01,l_77b7
        mov     dptr,#0x0bfd
        movx    a,@dptr
        cjne    a,#0x10,l_77af
        clr     a
        mov     dptr,#0xf346
        movx    @dptr,a
        mov     dptr,#0x0503
        inc     a
        movx    @dptr,a
l_77af:
        mov     dptr,#0x0bfd
l_77b2:
        mov     a,#0x01
        movx    @dptr,a
        sjmp    l_77d3
l_77b7:
        mov     a,r7
        cjne    a,#0x10,l_77d3
        mov     dptr,#0x0bfd
        movx    a,@dptr
        cjne    a,#0x01,l_77cd
        clr     a
        mov     dptr,#0xf346
        movx    @dptr,a
        mov     dptr,#0x0503
        mov     a,#0x02
        movx    @dptr,a
l_77cd:
        mov     dptr,#0x0bfd
l_77d0:
        mov     a,#0x10
        movx    @dptr,a
l_77d3:
        mov     dptr,#0x0503
        movx    a,@dptr
        mov     r7,a
        ret

        .org    0x77d9
rx_ana_eq_scan:
        mov     dptr,#0x0501
        mov     a,r7
        movx    @dptr,a
        inc     dptr
        mov     a,r5
        movx    @dptr,a
        inc     dptr
        mov     a,r3
        movx    @dptr,a
        clr     a
        inc     dptr
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        mov     r0,#0x06
        mov     r4,#0x05
        mov     r5,#0x01
        mov     r3,#0xff
        mov     r2,#>t_afa2
        mov     r1,#<t_afa2
        mov     r6,a
        mov     r7,#0x0b
        lcall   c51_copy
        clr     a
        mov     dptr,#0x0511
        movx    @dptr,a
        mov     dptr,#0x0501
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0503
        movx    a,@dptr
        mov     r5,a
        lcall   f_a2af
        lcall   f_da54
        clr     a
        mov     dptr,#0x0504
        movx    @dptr,a
l_7815:
        mov     dptr,#0x0504
        movx    a,@dptr
        mov     r5,a
        clr     c
        subb    a,#0x0b
        jnc     l_7891
        mov     dptr,#0x0501
        movx    a,@dptr
        mov     r7,a
        lcall   f_754b
        mov     r7,#0x01
        mov     r6,#0x00
        lcall   delay_ms
        lcall   f_a03b
        mov     r7,#0x01
        mov     r6,#0x00
        lcall   delay_ms
        mov     dptr,#0x0502
        movx    a,@dptr
        mov     r7,a
        lcall   f_da9e
        mov     r7,#0x05
        mov     r6,#0x00
        lcall   delay_ms
        mov     dptr,#0x0502
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0504
        movx    a,@dptr
        mov     r5,a
        lcall   f_b5b9
        mov     dptr,#0x0504
        movx    a,@dptr
        xrl     a,r7
        jnz     l_7889
        mov     r7,#0x0a
        mov     r6,a
        lcall   delay_ms
        mov     dptr,#0x0502
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0504
        movx    a,@dptr
        mov     r5,a
        lcall   f_b5b9
        mov     dptr,#0x0504
        movx    a,@dptr
        mov     r6,a
        cjne    a,ar7,l_7889
        inc     dptr
        movx    a,@dptr
        add     a,#<0x0506
        mov     dpl,a
        clr     a
        addc    a,#>0x0506
        mov     dph,a
        mov     a,r6
        movx    @dptr,a
        mov     dptr,#0x0505
        movx    a,@dptr
        inc     a
        movx    @dptr,a
l_7889:
        mov     dptr,#0x0504
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        sjmp    l_7815
l_7891:
        mov     dptr,#0x0505
        movx    a,@dptr
        mov     r6,a
        jnz     l_789a
        sjmp    l_7910
l_789a:
        mov     a,r6
        jnb     acc.0,l_78bb
        mov     dptr,#0x0501
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0505
        movx    a,@dptr
        mov     r6,a
        lcall   f_a02b
        mov     r7,#0x01
        mov     r6,#0x00
        lcall   delay_ms
        lcall   f_da54
        mov     dptr,#0x0511
        mov     a,#0x01
        movx    @dptr,a
l_78bb:
        mov     dptr,#0x0505
        movx    a,@dptr
        mov     r6,a
        jb      acc.0,l_78dc
        mov     dptr,#0x0501
        movx    a,@dptr
        mov     r7,a
        mov     a,r6
        lcall   f_a02b
        mov     r7,#0x01
        mov     r6,#0x00
        lcall   delay_ms
        lcall   f_da54
        mov     dptr,#0x0511
        mov     a,#0x01
        movx    @dptr,a
l_78dc:
        mov     r3,#0xff
        mov     r2,#>s_af69
        mov     r1,#<s_af69             ; "RX%bx:%bx AnaEQ %.2bx"
        mov     dptr,#0x0501
        movx    a,@dptr
        mov     dptr,#0x0721
        movx    @dptr,a
        mov     dptr,#0x0502
        movx    a,@dptr
        mov     dptr,#0x0722
        movx    @dptr,a
        mov     dptr,#0x0505
        movx    a,@dptr
        mov     r7,a
        clr     c
        rrc     a
        add     a,#<0x0506
        mov     dpl,a
        clr     a
        addc    a,#>0x0506
        mov     dph,a
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r6,a
        mov     a,r7
        add     a,r6
        mov     dptr,#0x0723
        movx    @dptr,a
        lcall   printf
l_7910:
        mov     dptr,#0x0511
        movx    a,@dptr
        mov     r7,a
        ret

; 受信側の終端抵抗を校正する。
        .org    0x7916
rx_cal_rterm:
        clr     a
        mov     dptr,#0x04ee
        movx    @dptr,a
        mov     a,r7
        dec     a
        jz      l_797a
        dec     a
        jnz     l_7925
        ljmp    l_79c2
l_7925:
        dec     a
        jnz     l_792b
        ljmp    l_7a06
l_792b:
        add     a,#0x03
        jz      l_7932
        ljmp    l_7a4f
l_7932:
        mov     dptr,#0xe210
        movx    a,@dptr
        orl     a,#0x04
        movx    @dptr,a
        mov     dptr,#0xe74f
        movx    a,@dptr
        orl     a,#0x01
        movx    @dptr,a
        mov     r7,#0x01
        mov     r6,#0x00
        lcall   delay_ms
        mov     dptr,#0xe756
        movx    a,@dptr
        jb      acc.2,l_7951
        ljmp    l_7a4f
l_7951:
        mov     dptr,#0xe758
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x04ee
        movx    @dptr,a
        mov     dptr,#0xe235
        mov     a,#0x0f
        movx    @dptr,a
        mov     dptr,#0xe231
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0xe232
        movx    @dptr,a
        mov     dptr,#0xe233
        movx    @dptr,a
        mov     dptr,#0xe234
        movx    @dptr,a
        mov     r3,#0xff
        mov     r2,#>s_a0cf
        mov     r1,#<s_a0cf             ; "RX0 rterm cali=%bx"
        ljmp    l_7a48
l_797a:
        mov     dptr,#0xe218
        movx    a,@dptr
        orl     a,#0x04
        movx    @dptr,a
        mov     dptr,#0xe74f
        movx    a,@dptr
        orl     a,#0x02
        movx    @dptr,a
        mov     r7,#0x01
        mov     r6,#0x00
        lcall   delay_ms
        mov     dptr,#0xe756
        movx    a,@dptr
        jb      acc.6,l_7999
        ljmp    l_7a4f
l_7999:
        mov     dptr,#0xe75a
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x04ee
        movx    @dptr,a
        mov     dptr,#0xe23d
        mov     a,#0x0f
        movx    @dptr,a
        mov     dptr,#0xe239
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0xe23a
        movx    @dptr,a
        mov     dptr,#0xe23b
        movx    @dptr,a
        mov     dptr,#0xe23c
        movx    @dptr,a
        mov     r3,#0xff
        mov     r2,#>s_a0e4
        mov     r1,#<s_a0e4             ; "RX1 rterm cali=%bx"
        ljmp    l_7a48
l_79c2:
        mov     dptr,#0xe220
        movx    a,@dptr
        orl     a,#0x04
        movx    @dptr,a
        mov     dptr,#0xe74f
        movx    a,@dptr
        orl     a,#0x04
        movx    @dptr,a
        mov     r7,#0x02
        mov     r6,#0x00
        lcall   delay_ms
        mov     dptr,#0xe757
        movx    a,@dptr
        jnb     acc.2,l_7a4f
        mov     dptr,#0xe75c
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x04ee
        movx    @dptr,a
        mov     dptr,#0xe245
        mov     a,#0x0f
        movx    @dptr,a
        mov     dptr,#0xe241
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0xe242
        movx    @dptr,a
        mov     dptr,#0xe243
        movx    @dptr,a
        mov     dptr,#0xe244
        movx    @dptr,a
        mov     r3,#0xff
        mov     r2,#>s_a0f9
        mov     r1,#<s_a0f9             ; "RX2 rterm cali=%bx"
        sjmp    l_7a48
l_7a06:
        mov     dptr,#0xe228
        movx    a,@dptr
        orl     a,#0x04
        movx    @dptr,a
        mov     dptr,#0xe74f
        movx    a,@dptr
        orl     a,#0x08
        movx    @dptr,a
        mov     r7,#0x01
        mov     r6,#0x00
        lcall   delay_ms
        mov     dptr,#0xe757
        movx    a,@dptr
        jnb     acc.6,l_7a4f
        mov     dptr,#0xe75e
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x04ee
        movx    @dptr,a
        mov     dptr,#0xe24d
        mov     a,#0x0f
        movx    @dptr,a
        mov     dptr,#0xe249
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0xe24a
        movx    @dptr,a
        mov     dptr,#0xe24b
        movx    @dptr,a
        mov     dptr,#0xe24c
        movx    @dptr,a
        mov     r3,#0xff
        mov     r2,#>s_a10e
        mov     r1,#<s_a10e             ; "RX3 rterm cali=%bx"
l_7a48:
        mov     dptr,#0x0721
        movx    @dptr,a
        lcall   printf
l_7a4f:
        ret

; GPIOに出力する。引数r7=番号、r5=値。
        .org    0x7a50
gpio_write:
        mov     r4,ar7
        mov     r1,ar5
        mov     a,r4
        clr     c
        subb    a,#0x03
        jnc     l_7a96
        mov     dptr,#0x0502
        mov     a,#0xe3
        movx    @dptr,a
        inc     dptr
        mov     a,#0xb9
        movx    @dptr,a
        mov     a,r4
        anl     a,#0x03
        add     a,acc
        mov     r6,a
        mov     a,#0x30
        mov     r0,ar6
        inc     r0
        sjmp    l_7a73
l_7a71:
        clr     c
        rrc     a
l_7a73:
        djnz    r0,l_7a71
        mov     r7,a
        cpl     a
        mov     dptr,#0x0505
        movx    @dptr,a
        mov     a,r1
        jnz     l_7a8f
        mov     a,#0x20
        mov     r0,ar6
        inc     r0
        sjmp    l_7a87
l_7a85:
        clr     c
        rrc     a
l_7a87:
        djnz    r0,l_7a85
        mov     dptr,#0x0504
        movx    @dptr,a
        sjmp    l_7af2
l_7a8f:
        mov     dptr,#0x0504
        mov     a,r7
        movx    @dptr,a
        sjmp    l_7af2
l_7a96:
        mov     a,r4
        setb    c
        subb    a,#0x02
        jc      l_7b13
        mov     a,r4
        subb    a,#0x13
        jnc     l_7b13
        mov     a,r4
        add     a,#0xfd
        mov     r7,a
        clr     a
        addc    a,#0xff
        mov     r6,a
        mov     a,r7
        mov     r0,#0x02
l_7aac:
        xch     a,r6
        clr     c
        rrc     a
        xch     a,r6
        rrc     a
        djnz    r0,l_7aac
        add     a,#0xba
        mov     r6,a
        clr     a
        addc    a,#0xe3
        mov     dptr,#0x0502
        movx    @dptr,a
        inc     dptr
        xch     a,r6
        movx    @dptr,a
        mov     a,r4
        add     a,#0xfd
        anl     a,#0x03
        add     a,acc
        mov     r6,a
        mov     a,#0xc0
        mov     r0,ar6
        inc     r0
        sjmp    l_7ad1
l_7acf:
        clr     c
        rrc     a
l_7ad1:
        djnz    r0,l_7acf
        mov     r7,a
        cpl     a
        mov     dptr,#0x0505
        movx    @dptr,a
        mov     a,r1
        jnz     l_7aed
        mov     a,#0x80
        mov     r0,ar6
        inc     r0
        sjmp    l_7ae5
l_7ae3:
        clr     c
        rrc     a
l_7ae5:
        djnz    r0,l_7ae3
        mov     dptr,#0x0504
        movx    @dptr,a
        sjmp    l_7af2
l_7aed:
        mov     dptr,#0x0504
        mov     a,r7
        movx    @dptr,a
l_7af2:
        mov     dptr,#0x0502
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        mov     dpl,a
        mov     dph,r4
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0505
        movx    a,@dptr
        mov     r6,a
        mov     a,r7
        anl     a,r6
        mov     r6,a
        mov     dptr,#0x0504
        movx    a,@dptr
        orl     a,r6
        mov     dpl,r5
        mov     dph,r4
        movx    @dptr,a
        ret
l_7b13:
        mov     a,r4
        xrl     a,#0x13
        jnz     l_7b32
        mov     dptr,#0xe3be
        movx    a,@dptr
        anl     a,#0xf3
        mov     r6,a
        mov     a,r1
        jnz     l_7b28
        mov     a,r6
        orl     a,#0x08
        mov     r6,a
        sjmp    l_7b2c
l_7b28:
        mov     a,r6
        orl     a,#0x0c
        mov     r6,a
l_7b2c:
        mov     dptr,#0xe3be
        mov     a,r6
        movx    @dptr,a
        ret
l_7b32:
        mov     a,r4
        xrl     a,#0x14
        jnz     l_7b4d
        mov     dptr,#0xe3b8
        movx    a,@dptr
        anl     a,#0x3f
        mov     r6,a
        mov     a,r1
        jnz     l_7b47
        mov     a,r6
        orl     a,#0x80
        mov     r6,a
        sjmp    l_7b81
l_7b47:
        mov     a,r6
        orl     a,#0xc0
        mov     r6,a
        sjmp    l_7b81
l_7b4d:
        mov     a,r4
        xrl     a,#0x15
        jnz     l_7b68
        mov     dptr,#0xe3b8
        movx    a,@dptr
        anl     a,#0xcf
        mov     r6,a
        mov     a,r1
        jnz     l_7b62
        mov     a,r6
        orl     a,#0x20
        mov     r6,a
        sjmp    l_7b66
l_7b62:
        mov     a,r6
        orl     a,#0x30
        mov     r6,a
l_7b66:
        sjmp    l_7b81
l_7b68:
        mov     a,r4
        xrl     a,#0x16
        jnz     l_7b86
        mov     dptr,#0xe3b8
        movx    a,@dptr
        anl     a,#0xf3
        mov     r6,a
        mov     a,r1
        jnz     l_7b7d
        mov     a,r6
        orl     a,#0x08
        mov     r6,a
        sjmp    l_7b81
l_7b7d:
        mov     a,r6
        orl     a,#0x0c
        mov     r6,a
l_7b81:
        mov     dptr,#0xe3b8
        mov     a,r6
        movx    @dptr,a
l_7b86:
        ret

        .org    0x7b87
f_7b87:
        mov     dptr,#0x050b
        mov     a,r7
        movx    @dptr,a
        inc     dptr
        mov     a,#0x03
        movx    @dptr,a
        clr     a
        mov     dptr,#0x050e
        movx    @dptr,a
        cjne    r7,#0x01,l_7ba7
        mov     dptr,#0x050d
        inc     a
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        mov     r3,#0xff
        mov     r2,#>s_aca8
        mov     r1,#<s_aca8             ; "Aud=2ch"
        sjmp    l_7bd3
l_7ba7:
        mov     dptr,#0x050b
        movx    a,@dptr
        cjne    a,#0x02,l_7bc0
        mov     dptr,#0x050d
        mov     a,#0x05
        movx    @dptr,a
        inc     dptr
        mov     a,#0x02
        movx    @dptr,a
        mov     r3,#0xff
        mov     r2,#>s_acb2
        mov     r1,#<s_acb2             ; "Aud=5.1ch"
        sjmp    l_7bd3
l_7bc0:
        mov     dptr,#0x050b
        movx    a,@dptr
        cjne    a,#0x03,l_7bd8
        mov     dptr,#0x050d
        mov     a,#0x07
        movx    @dptr,a
        mov     r3,#0xff
        mov     r2,#>s_acbe
        mov     r1,#<s_acbe             ; "Aud=7.1ch"
l_7bd3:
        lcall   printf
        sjmp    l_7be1
l_7bd8:
        mov     r3,#0xff
        mov     r2,#>s_acca
        mov     r1,#<s_acca             ; "Aud=pass"
        ljmp    printf
l_7be1:
        clr     a
        mov     r3,a
l_7be3:
        mov     dptr,#0x084a
        movx    a,@dptr
        mov     r6,a
        mov     a,r3
        clr     c
        subb    a,r6
        jc      l_7bf0
        ljmp    l_7cb3
l_7bf0:
        mov     a,#0x4b
        add     a,r3
        mov     dpl,a
        clr     a
        addc    a,#0x08
        mov     dph,a
        movx    a,@dptr
        xrl     a,#0x01
        jz      l_7c02
        ljmp    l_7caf
l_7c02:
        mov     a,#0x69
        add     a,r3
        mov     dpl,a
        clr     a
        addc    a,#0x08
        mov     dph,a
        movx    a,@dptr
        mov     r6,a
        mov     dptr,#0x050c
        movx    a,@dptr
        mov     r5,a
        mov     a,r6
        mov     b,r5
        div     ab
        mov     dptr,#0x050f
        movx    @dptr,a
        clr     a
        mov     r6,a
l_7c1d:
        mov     dptr,#0x050f
        movx    a,@dptr
        mov     r5,a
        mov     a,r6
        clr     c
        subb    a,r5
        jc      l_7c2a
        ljmp    l_7caf
l_7c2a:
        mov     dptr,#0x050c
        movx    a,@dptr
        mov     r5,a
        mov     a,r6
        mov     b,r5
        mul     ab
        mov     r5,a
        mov     a,#0x5a
        add     a,r3
        mov     dpl,a
        clr     a
        addc    a,#0x08
        mov     dph,a
        movx    a,@dptr
        add     a,r5
        mov     dptr,#0x0510
        movx    @dptr,a
        movx    a,@dptr
        mov     r7,a
        add     a,#<0x074a
        mov     dpl,a
        clr     a
        addc    a,#>0x074a
        mov     dph,a
        movx    a,@dptr
        anl     a,#0xf8
        movx    @dptr,a
        mov     a,#0x4a
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#0x07
        mov     dph,a
        push    dph
        push    dpl
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x050d
        movx    a,@dptr
        mov     r5,a
        mov     a,r7
        orl     a,r5
        pop     dpl
        pop     dph
        movx    @dptr,a
        mov     dptr,#0x050e
        movx    a,@dptr
        mov     r7,a
        jz      l_7cab
        mov     dptr,#0x0510
        movx    a,@dptr
        mov     r5,a
        add     a,#<0x074a
        mov     dpl,a
        clr     a
        addc    a,#>0x074a
        mov     dph,a
        movx    a,@dptr
        anl     a,#0x87
        movx    @dptr,a
        mov     a,r7
        rlc     a
        rlc     a
        rlc     a
        anl     a,#0xf8
        mov     r7,a
        mov     a,#0x4a
        add     a,r5
        mov     dpl,a
        clr     a
        addc    a,#0x07
        mov     dph,a
        movx    a,@dptr
        orl     a,r7
        mov     r7,a
        mov     dptr,#0x0510
        movx    a,@dptr
        add     a,#<0x074a
        mov     dpl,a
        clr     a
        addc    a,#>0x074a
        mov     dph,a
        mov     a,r7
        movx    @dptr,a
l_7cab:
        inc     r6
        ljmp    l_7c1d
l_7caf:
        inc     r3
        ljmp    l_7be3
l_7cb3:
        ret

; HPDを下げる処理を最初から始める。
        .org    0x7cb4
rx_hpd_low_start:
        mov     dptr,#0x04ea
        movx    a,@dptr
        mov     r7,a
        mov     r5,#0x01

; HPDを下げて0.5秒待つ。引数r7=ポート、r5=1で最初から。待ち終わるとr7=1を返す。
; この間にPCのBIOSがモニターを探すと、見つけられずに画面を出さない。
        .org    0x7cbb
rx_hpd_low:
        mov     dptr,#0x04fb
        mov     a,r7
        movx    @dptr,a
        clr     a
        inc     dptr
        movx    @dptr,a
        mov     a,r5
        cjne    a,#0x01,l_7d06
        mov     dptr,#tick
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x04fb
        movx    a,@dptr
        mov     r3,a
        add     a,acc
        add     a,acc
        add     a,#<hpd_low_from
        mov     dpl,a
        clr     a
        addc    a,#>hpd_low_from
        mov     dph,a
        lcall   c51_lstxdata
        mov     a,#<hpd_low_step
        add     a,r3
        mov     dpl,a
        clr     a
        addc    a,#>hpd_low_step
        mov     dph,a
        clr     a
        movx    @dptr,a
        mov     a,r3
        add     a,acc
        add     a,#<hpd_low_wait
        mov     dpl,a
        clr     a
        addc    a,#>hpd_low_wait
        mov     dph,a
        clr     a
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
l_7d06:
        mov     dptr,#0x04fb
        movx    a,@dptr
        mov     b,#0x04
        mul     ab
        add     a,#0x09
        mov     r1,a
        mov     a,#0x0b
        addc    a,b
        mov     r2,a
        mov     r3,#0x01
        movx    a,@dptr
        add     a,acc
        add     a,#<hpd_low_wait
        mov     dpl,a
        clr     a
        addc    a,#>hpd_low_wait
        mov     dph,a
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        lcall   elapsed
        mov     a,r7
        jnz     l_7d32
        ljmp    l_7dd8
l_7d32:
        mov     dptr,#tick
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x04fb
        movx    a,@dptr
        mov     r3,a
        add     a,acc
        add     a,acc
        add     a,#<hpd_low_from
        mov     dpl,a
        clr     a
        addc    a,#>hpd_low_from
        mov     dph,a
        lcall   c51_lstxdata
        mov     a,#<hpd_low_step
        add     a,r3
        mov     dpl,a
        clr     a
        addc    a,#>hpd_low_step
        mov     dph,a
        movx    a,@dptr
        jnz     l_7da9
        mov     r7,ar3
        lcall   rx_stop_outputs         ; 出力を止める
        mov     dptr,#0x04fb
        movx    a,@dptr
        mov     r7,a
        clr     a
        mov     r5,a
        lcall   f_ce97
        mov     dptr,#0x04fb
        movx    a,@dptr
        mov     r7,a
        clr     a
        mov     r5,a
        lcall   rx_set_hpd              ; HPDを下げる
        mov     dptr,#0x04fb
        movx    a,@dptr
        mov     r7,a
        lcall   f_c3fe
        mov     dptr,#0x04fb
        movx    a,@dptr
        mov     r7,a
        add     a,acc
        add     a,#<hpd_low_wait
        mov     dpl,a
        clr     a
        addc    a,#>hpd_low_wait
        mov     dph,a
        mov     a,#0x07                 ; 0x07d0=2000カウント=0.5秒。長いと、その間にEDIDを読んだPCが失敗する
        movx    @dptr,a
        inc     dptr
        mov     a,#0xd0
        movx    @dptr,a
        mov     a,#<hpd_low_step
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#>hpd_low_step
        mov     dph,a
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        sjmp    l_7dd8
l_7da9:
        mov     dptr,#0x04fb
        movx    a,@dptr
        mov     r7,a
        mov     r5,#0x01
        lcall   f_9d8d
        mov     dptr,#0x04fb
        movx    a,@dptr
        mov     r7,a
        add     a,#<hpd_low_step
        mov     dpl,a
        clr     a
        addc    a,#>hpd_low_step
        mov     dph,a
        clr     a
        movx    @dptr,a
        mov     a,r7
        add     a,acc
        add     a,#<hpd_low_wait
        mov     dpl,a
        clr     a
        addc    a,#>hpd_low_wait
        mov     dph,a
        clr     a
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        mov     dptr,#0x04fc
        inc     a
        movx    @dptr,a
l_7dd8:
        mov     dptr,#0x04fc
        movx    a,@dptr
        mov     r7,a
        ret

        .org    0x7dde
f_7dde:
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        mov     r5,#0x01

        .org    0x7de5
rx_error_count:
        mov     dptr,#0x04ff
        mov     a,r7
        movx    @dptr,a
        inc     dptr
        mov     a,r5
        movx    @dptr,a
        clr     a
        inc     dptr
        movx    @dptr,a
        cjne    r5,#0x01,l_7e05
        mov     dptr,#0x0af9
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        mov     r7,a
        lcall   f_da9e
        mov     r7,#0x01
        lcall   f_da9e
        ljmp    l_7eff
l_7e05:
        mov     dptr,#0x0500
        movx    a,@dptr
        cjne    a,#0x02,l_7e17
        mov     dptr,#0x0af9
        mov     a,#0x01
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        ljmp    l_7eff
l_7e17:
        mov     dptr,#board_type
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r7,a
        mov     dptr,#tx_route
        movx    a,@dptr
        add     a,r7
        mov     r7,a
        mov     dptr,#t_e682
        movc    a,@a+dptr
        mov     r6,a
        mov     a,r7
        mov     dptr,#t_e6a2
        movc    a,@a+dptr
        mov     dptr,#0x0502
        movx    @dptr,a
        mov     r7,ar6
        mov     dptr,#0x04ff
        movx    a,@dptr
        xrl     a,r7
        jnz     l_7e97
        mov     dptr,#0x0af9
        movx    a,@dptr
        xrl     a,#0x01
        jnz     l_7e97
        mov     r7,a
        lcall   f_0fca
        mov     a,r7
        jz      l_7e97
        mov     r3,#0xff
        mov     r2,#>s_6c15
        mov     r1,#<s_6c15             ; "F2RX%bx error count=%bx %bx | %bx %bx | %bx %bx"
        mov     dptr,#0x04ff
        movx    a,@dptr
        mov     dptr,#0x0721
        movx    @dptr,a
        mov     dptr,#0xf264
        movx    a,@dptr
        mov     dptr,#0x0722
        movx    @dptr,a
        mov     dptr,#0xf265
        movx    a,@dptr
        mov     dptr,#0x0723
        movx    @dptr,a
        mov     dptr,#0xf266
        movx    a,@dptr
        mov     dptr,#0x0724
        movx    @dptr,a
        mov     dptr,#0xf267
        movx    a,@dptr
        mov     dptr,#0x0725
        movx    @dptr,a
        mov     dptr,#0xf268
        movx    a,@dptr
        mov     dptr,#0x0726
        movx    @dptr,a
        mov     dptr,#0xf269
        movx    a,@dptr
        mov     dptr,#0x0727
        movx    @dptr,a
        lcall   printf
        clr     a
        mov     r7,a
        lcall   f_da9e
        mov     dptr,#0x0501
        mov     a,#0x01
        movx    @dptr,a
l_7e97:
        mov     dptr,#0x0502
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x04ff
        movx    a,@dptr
        xrl     a,r7
        jnz     l_7eff
        mov     dptr,#0x0afa
        movx    a,@dptr
        xrl     a,#0x01
        jnz     l_7eff
        mov     r7,#0x01
        lcall   f_0fca
        mov     a,r7
        jz      l_7eff
        mov     r3,#0xff
        mov     r2,#>s_6c47
        mov     r1,#<s_6c47             ; "F3RX%bx error count=%bx %bx | %bx %bx | %bx %bx"
        mov     dptr,#0x04ff
        movx    a,@dptr
        mov     dptr,#0x0721
        movx    @dptr,a
        mov     dptr,#0xf364
        movx    a,@dptr
        mov     dptr,#0x0722
        movx    @dptr,a
        mov     dptr,#0xf365
        movx    a,@dptr
        mov     dptr,#0x0723
        movx    @dptr,a
        mov     dptr,#0xf366
        movx    a,@dptr
        mov     dptr,#0x0724
        movx    @dptr,a
        mov     dptr,#0xf367
        movx    a,@dptr
        mov     dptr,#0x0725
        movx    @dptr,a
        mov     dptr,#0xf368
        movx    a,@dptr
        mov     dptr,#0x0726
        movx    @dptr,a
        mov     dptr,#0xf369
        movx    a,@dptr
        mov     dptr,#0x0727
        movx    @dptr,a
        lcall   printf
        mov     r7,#0x01
        lcall   f_da9e
        mov     dptr,#0x0501
        mov     a,#0x01
        movx    @dptr,a
l_7eff:
        mov     dptr,#0x0501
        movx    a,@dptr
        mov     r7,a
        ret

        .org    0x7f05
f_7f05:
        mov     dptr,#0x054c
        mov     a,r7
        movx    @dptr,a
        inc     dptr
        mov     a,r5
        movx    @dptr,a
        inc     dptr
        mov     a,r3
        movx    @dptr,a
        inc     dptr
        mov     a,r2
        movx    @dptr,a
        inc     dptr
        mov     a,r1
        movx    @dptr,a
        clr     a
        inc     dptr
        movx    @dptr,a
l_7f19:
        mov     dptr,#0x054c
        movx    a,@dptr
        mov     r7,a
        mov     b,#0x2e
        mul     ab
        add     a,#<0x084a
        mov     dpl,a
        clr     a
        addc    a,#>0x084a
        mov     dph,a
        movx    a,@dptr
        mov     r6,a
        mov     dptr,#0x0551
        movx    a,@dptr
        mov     r5,a
        clr     c
        subb    a,r6
        jc      l_7f39
        ljmp    l_8023
l_7f39:
        mov     a,r7
        mov     b,#0x2e
        mul     ab
        add     a,#<0x084b
        mov     dpl,a
        clr     a
        addc    a,#>0x084b
        mov     dph,a
        mov     a,dpl
        add     a,r5
        mov     dpl,a
        clr     a
        addc    a,dph
        mov     dph,a
        movx    a,@dptr
        xrl     a,#0x07
        jz      l_7f59
        ljmp    l_801a
l_7f59:
        mov     dptr,#0x0551
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x054c
        movx    a,@dptr
        mov     r6,a
        mov     b,#0x2e
        mul     ab
        add     a,#<0x085a
        mov     dpl,a
        clr     a
        addc    a,#>0x085a
        mov     dph,a
        mov     a,dpl
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,dph
        mov     dph,a
        movx    a,@dptr
        mov     r5,a
        mov     a,r6
        mov     b,#0x80
        mul     ab
        add     a,#<0x074a
        mov     dpl,a
        clr     a
        addc    a,#>0x074a
        mov     dph,a
        mov     a,dpl
        add     a,r5
        mov     dpl,a
        clr     a
        addc    a,dph
        mov     dph,a
        movx    a,@dptr
        mov     r6,a
        mov     dptr,#0x054d
        movx    a,@dptr
        mov     r5,a
        mov     a,r6
        xrl     a,r5
        jnz     l_801a
        mov     dptr,#0x054c
        movx    a,@dptr
        mov     r6,a
        mov     b,#0x2e
        mul     ab
        add     a,#<0x0869
        mov     dpl,a
        clr     a
        addc    a,#>0x0869
        mov     dph,a
        mov     a,dpl
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,dph
        mov     dph,a
        movx    a,@dptr
        add     a,#0xff
        mov     r5,a
        clr     a
        addc    a,#0xff
        mov     r4,a
        push    ar4
        push    ar5
        mov     a,r6
        mov     b,#0x80
        mul     ab
        add     a,#0x4b
        mov     r1,a
        mov     a,#0x07
        addc    a,b
        mov     r2,a
        mov     r3,#0x01
        mov     dptr,#0x0551
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x054c
        movx    a,@dptr
        mov     b,#0x2e
        mul     ab
        add     a,#<0x085a
        mov     dpl,a
        clr     a
        addc    a,#>0x085a
        mov     dph,a
        mov     a,dpl
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,dph
        mov     dph,a
        movx    a,@dptr
        add     a,r1
        mov     r1,a
        clr     a
        addc    a,r2
        mov     r2,a
        push    ar3
        push    ar2
        mov     dptr,#0x054e
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r0,a
        mov     r4,ar2
        mov     r5,ar3
        pop     ar2
        pop     ar3
        pop     ar7
        pop     ar6
        lcall   c51_copy
l_801a:
        mov     dptr,#0x0551
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        ljmp    l_7f19
l_8023:
        ret
l_8024:
        mov     dptr,#0x0506
        mov     a,r7
        movx    @dptr,a
        inc     dptr
        mov     a,r3
        movx    @dptr,a
        inc     dptr
        mov     a,r2
        movx    @dptr,a
        inc     dptr
        mov     a,r1
        movx    @dptr,a
        clr     a
        inc     dptr
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        mov     r0,#0x0c
        mov     r4,#0x05
        mov     r5,#0x01
        mov     r3,#0xff
        mov     r2,#>t_286e
        mov     r1,#<t_286e
        mov     r6,#0x01
        mov     r7,#0x80
        lcall   c51_copy
        mov     dptr,#0x0506
        movx    a,@dptr
        dec     a
        jz      l_8067
        inc     a
        jnz     l_8078
        clr     a
        mov     r7,a
        lcall   tx_has_hpd
        cjne    r7,#0x01,l_8078
        mov     r3,#0x01
        mov     r2,#0x05
        mov     r1,#0x0c
        lcall   edid_read_tx0
        sjmp    l_8078
l_8067:
        mov     r7,#0x01
        lcall   tx_has_hpd
        cjne    r7,#0x01,l_8078
        mov     r3,#0x01
        mov     r2,#0x05
        mov     r1,#0x0c
        lcall   edid_read_tx1
l_8078:
        mov     dptr,#0x0507
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r0,a
        mov     r4,ar2
        mov     r5,ar3
        mov     r3,#0x01
        mov     r2,#0x05
        mov     r1,#0x0c
        mov     r6,#0x00
        mov     r7,#0x80
        lcall   c51_copy
        mov     dptr,#0x058c
        movx    a,@dptr
        cjne    a,#0x02,l_80bc
        inc     dptr
        movx    a,@dptr
        cjne    a,#0x03,l_80bc
        mov     dptr,#0x0507
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        add     a,#0x80
        mov     r1,a
        clr     a
        addc    a,r2
        mov     r0,ar1
        mov     r4,a
        mov     r5,ar3
        mov     r3,#0x01
        mov     r2,#0x05
        mov     r1,#0x8c
        sjmp    l_80e2
l_80bc:
        mov     dptr,#0x060c
        movx    a,@dptr
        cjne    a,#0x02,l_80e9
        inc     dptr
        movx    a,@dptr
        cjne    a,#0x03,l_80e9
        mov     dptr,#0x0507
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        add     a,#0x80
        mov     r1,a
        clr     a
        addc    a,r2
        mov     r0,ar1
        mov     r4,a
        mov     r5,ar3
        mov     r3,#0x01
        mov     r2,#0x06
        mov     r1,#0x0c
l_80e2:
        mov     r6,#0x00
        mov     r7,#0x80
        lcall   c51_copy
l_80e9:
        mov     dptr,#0x058c
        movx    a,@dptr
        cjne    a,#0x70,l_8112
        inc     dptr
        movx    a,@dptr
        cjne    a,#0x12,l_8112
        mov     dptr,#0x0507
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        add     a,#0x00
        mov     r1,a
        mov     a,r2
        addc    a,#0x01
        mov     r0,ar1
        mov     r4,a
        mov     r5,ar3
        mov     r3,#0x01
        mov     r2,#0x05
        mov     r1,#0x8c
        sjmp    l_8139
l_8112:
        mov     dptr,#0x060c
        movx    a,@dptr
        cjne    a,#0x70,l_8140
        inc     dptr
        movx    a,@dptr
        cjne    a,#0x12,l_8140
        mov     dptr,#0x0507
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        add     a,#0x00
        mov     r1,a
        mov     a,r2
        addc    a,#0x01
        mov     r0,ar1
        mov     r4,a
        mov     r5,ar3
        mov     r3,#0x01
        mov     r2,#0x06
        mov     r1,#0x0c
l_8139:
        mov     r6,#0x00
        mov     r7,#0x80
        lcall   c51_copy
l_8140:
        ret

; 状態の変数を初期化する。
        .org    0x8141
state_init:
        mov     r6,#0x00
        mov     r7,#0x1e
        mov     r5,#0x00
        mov     r3,#0x01
        mov     r2,#>rx_state
        mov     r1,#<rx_state
        lcall   c51_memset
        clr     a
        mov     dptr,#0x04c0
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        mov     dptr,#0x04c6
        inc     a
        movx    @dptr,a
        clr     a
        mov     dptr,#0x0000
        movx    @dptr,a
        mov     dptr,#0x04e6
        lcall   c51_lstkxdata
        .db     0x00,0x00,0x00,0x00
        mov     dptr,#tick
        lcall   c51_lstkxdata
        .db     0x00,0x00,0x00,0x00
        clr     a
        mov     dptr,#0x04e5
        movx    @dptr,a
        mov     r3,#0x01
        mov     r2,#>rx_state
        mov     r1,#<rx_state
        mov     dptr,#0x050d
        movx    @dptr,a
        inc     dptr
        mov     a,#0x1e
        movx    @dptr,a
        mov     r7,#0x00
        mov     r6,#0x01
        mov     r5,#0x01
        mov     r4,#0x00
        lcall   f_8c0d
        mov     dptr,#0x04e4
        movx    a,@dptr
        cjne    a,#0xaa,l_81ac
        mov     dptr,#tx_source
        movx    a,@dptr
        clr     c
        subb    a,#0x04
        jnc     l_81ac
        inc     dptr
        movx    a,@dptr
        clr     c
        subb    a,#0x04
        jc      l_81bf
l_81ac:
        mov     dptr,#tx_source
        mov     a,#0x02
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        clr     a
        mov     dptr,#0x04e1
        movx    @dptr,a
        mov     dptr,#0x04df
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
l_81bf:
        mov     dptr,#tx_source         ; どちらの出力も、入力はPCのポート2
        mov     a,#0x02
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        mov     dptr,#board_type
        dec     a
        movx    @dptr,a
        clr     a
        mov     r7,a
l_81ce:
        mov     a,#<rx_state
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#>rx_state
        mov     dph,a
        clr     a
        movx    @dptr,a
        mov     a,#<rx_scdc
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#>rx_scdc
        mov     dph,a
        clr     a
        movx    @dptr,a
        inc     r7
        mov     a,r7
        cjne    a,#0x04,l_81ce
        clr     a
        mov     r7,a
l_81ed:
        mov     a,#0xd9
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#0x04
        mov     dph,a
        mov     a,#0x01
        movx    @dptr,a
        mov     a,#0xcf
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#0x04
        mov     dph,a
        clr     a
        movx    @dptr,a
        mov     a,#0xd1
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#0x04
        mov     dph,a
        mov     a,#0x02
        movx    @dptr,a
        mov     a,#<tx_state
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#>tx_state
        mov     dph,a
        clr     a
        movx    @dptr,a
        inc     r7
        mov     a,r7
        cjne    a,#0x02,l_81ed
        clr     a
        mov     dptr,#0x04dd
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        mov     dptr,#0x04e0
        movx    @dptr,a
        mov     dptr,#0x04e2
        mov     a,#0x88
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        mov     dptr,#tx_source
        movx    a,@dptr
        add     a,acc
        add     a,acc
        mov     r7,a
        inc     dptr
        movx    a,@dptr
        add     a,r7
        mov     dptr,#tx_route
        movx    @dptr,a
        mov     dptr,#0x04e4
        mov     a,#0xaa
        movx    @dptr,a
        ljmp    l_da3a

; 入力ポートが変わった出力を始め直し、使わないポートのHPDを下げる。引数r7=1なら、今の入力を覚えるだけ。
        .org    0x8250
rx_switch:
        clr     a
        mov     dptr,#0x04f4
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        mov     a,r7
        cjne    a,#0x01,l_826c
        mov     dptr,#tx_source
        movx    a,@dptr
        mov     dptr,#0x0bfa
        movx    @dptr,a
        mov     dptr,#tx_source+1
        movx    a,@dptr
        mov     dptr,#0x0bfb
        movx    @dptr,a
        ret
l_826c:
        mov     dptr,#tx_source
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0bfa
        movx    a,@dptr
        xrl     a,r7
        jz      l_8298
        clr     a
        mov     r7,a
        lcall   tx_stop
        mov     r5,#0x01
        clr     a
        mov     r7,a
        lcall   tx_start
        mov     dptr,#tx_state
        mov     a,#0x03
        movx    @dptr,a
        mov     dptr,#0x04f4
        mov     a,#0x01
        movx    @dptr,a
        mov     dptr,#tx_source
        movx    a,@dptr
        mov     dptr,#0x0bfa
        movx    @dptr,a
l_8298:
        mov     dptr,#tx_source+1
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0bfb
        movx    a,@dptr
        xrl     a,r7
        jz      l_82c4
        mov     r7,#0x01
        lcall   tx_stop
        mov     r5,#0x01
        mov     r7,#0x01
        lcall   tx_start
        mov     dptr,#tx_state+1
        mov     a,#0x03
        movx    @dptr,a
        mov     dptr,#0x04f5
        mov     a,#0x01
        movx    @dptr,a
        mov     dptr,#tx_source+1
        movx    a,@dptr
        mov     dptr,#0x0bfb
        movx    @dptr,a
l_82c4:
        clr     a
        mov     dptr,#0x04f3
        movx    @dptr,a
l_82c9:
        mov     dptr,#0x04f3
        movx    a,@dptr
        mov     r7,a
        clr     c
        subb    a,#0x04
        jc      l_82d6
        ljmp    l_835a
l_82d6:
        mov     dptr,#tx_source
        movx    a,@dptr
        mov     r6,a
        mov     a,r7
        xrl     a,r6
        jz      l_82e9
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x04f3
        movx    a,@dptr
        xrl     a,r7
        jnz     l_8337
l_82e9:
        mov     dptr,#0x04f3
        movx    a,@dptr
        mov     r7,a
        cjne    a,ar6,l_830b
        inc     dptr
        movx    a,@dptr
        cjne    a,#0x01,l_830b
        mov     r5,#0x01
        lcall   rx_detect
        mov     dptr,#0x04f3
        movx    a,@dptr
        add     a,#<rx_state
        mov     dpl,a
        clr     a
        addc    a,#>rx_state
        mov     dph,a
        mov     a,#0x01
        movx    @dptr,a
l_830b:
        mov     dptr,#tx_source+1
        movx    a,@dptr
        mov     r6,a
        mov     dptr,#0x04f3
        movx    a,@dptr
        mov     r7,a
        xrl     a,r6
        jnz     l_8351
        mov     dptr,#0x04f5
        movx    a,@dptr
        xrl     a,#0x01
        jnz     l_8351
        mov     r5,#0x01
        lcall   rx_detect
        mov     dptr,#0x04f3
        movx    a,@dptr
        add     a,#<rx_state
        mov     dpl,a
        clr     a
        addc    a,#>rx_state
        mov     dph,a
        mov     a,#0x01
        movx    @dptr,a
        sjmp    l_8351
l_8337:
        mov     dptr,#0x04f3
        movx    a,@dptr
        mov     r7,a
        mov     r5,#0x01
        lcall   rx_hpd_low
        mov     dptr,#0x04f3
        movx    a,@dptr
        add     a,#<rx_state
        mov     dpl,a
        clr     a
        addc    a,#>rx_state
        mov     dph,a
        mov     a,#0x02
        movx    @dptr,a
l_8351:
        mov     dptr,#0x04f3
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        ljmp    l_82c9
l_835a:
        ret

        .org    0x835b
f_835b:
        mov     a,r7
        dec     a
        jnz     l_8362
        ljmp    l_83e2
l_8362:
        inc     a
        jz      l_8368
        ljmp    l_8463
l_8368:
        mov     a,r5
        xrl     a,#0x02
        jnz     l_839c
        mov     dptr,#0xebd6
        movx    a,@dptr
        orl     a,#0x01
        movx    @dptr,a
        mov     dptr,#0xeb06
        movx    a,@dptr
        orl     a,#0x88
        movx    @dptr,a
        mov     dptr,#0xeb09
        movx    a,@dptr
        orl     a,#0xc0
        movx    @dptr,a
        mov     dptr,#0xeb9f
        movx    a,@dptr
        orl     a,#0x40
        movx    @dptr,a
        mov     dptr,#0xebcf
        movx    a,@dptr
        orl     a,#0x80
        movx    @dptr,a
        mov     dptr,#0xebd7
        movx    a,@dptr
        orl     a,#0x04
        movx    @dptr,a
        mov     dptr,#0xebd6
        sjmp    l_8414
l_839c:
        mov     a,r5
        xrl     a,#0x01
        mov     dptr,#0xebd6
        jnz     l_83d0
        movx    a,@dptr
        orl     a,#0x01
        movx    @dptr,a
        mov     dptr,#0xeb06
        movx    a,@dptr
        orl     a,#0x88
        movx    @dptr,a
        mov     dptr,#0xeb09
        movx    a,@dptr
        orl     a,#0xc0
        movx    @dptr,a
        mov     dptr,#0xeb9f
        movx    a,@dptr
        orl     a,#0x40
        movx    @dptr,a
        mov     dptr,#0xebcf
        movx    a,@dptr
        orl     a,#0x80
        movx    @dptr,a
        mov     dptr,#0xebd7
        movx    a,@dptr
        orl     a,#0x04
        movx    @dptr,a
        mov     dptr,#0xebd6
        sjmp    l_844a
l_83d0:
        movx    a,@dptr
        anl     a,#0xfe
        movx    @dptr,a
        mov     dptr,#0xeb06
        mov     a,#0xd0
        movx    @dptr,a
        anl     a,#0x7f
        movx    @dptr,a
        mov     dptr,#0xeb09
        sjmp    l_8460
l_83e2:
        mov     a,r5
        xrl     a,#0x02
        jnz     l_8418
        mov     dptr,#0xeed6
        movx    a,@dptr
        orl     a,#0x01
        movx    @dptr,a
        mov     dptr,#0xee06
        movx    a,@dptr
        orl     a,#0x88
        movx    @dptr,a
        mov     dptr,#0xee09
        movx    a,@dptr
        orl     a,#0xc0
        movx    @dptr,a
        mov     dptr,#0xee9f
        movx    a,@dptr
        orl     a,#0x40
        movx    @dptr,a
        mov     dptr,#0xeecf
        movx    a,@dptr
        orl     a,#0x80
        movx    @dptr,a
        mov     dptr,#0xeed7
        movx    a,@dptr
        orl     a,#0x04
        movx    @dptr,a
        mov     dptr,#0xeed6
l_8414:
        mov     a,#0x70
        sjmp    l_844c
l_8418:
        mov     a,r5
        xrl     a,#0x01
        mov     dptr,#0xeed6
        jnz     l_8450
        movx    a,@dptr
        orl     a,#0x01
        movx    @dptr,a
        mov     dptr,#0xee06
        movx    a,@dptr
        orl     a,#0x88
        movx    @dptr,a
        mov     dptr,#0xee09
        movx    a,@dptr
        orl     a,#0xc0
        movx    @dptr,a
        mov     dptr,#0xee9f
        movx    a,@dptr
        orl     a,#0x40
        movx    @dptr,a
        mov     dptr,#0xeecf
        movx    a,@dptr
        orl     a,#0x80
        movx    @dptr,a
        mov     dptr,#0xeed7
        movx    a,@dptr
        orl     a,#0x04
        movx    @dptr,a
        mov     dptr,#0xeed6
l_844a:
        mov     a,#0x74
l_844c:
        movx    @dptr,a
        inc     a
        movx    @dptr,a
        ret
l_8450:
        movx    a,@dptr
        anl     a,#0xfe
        movx    @dptr,a
        mov     dptr,#0xee06
        mov     a,#0xd0
        movx    @dptr,a
        anl     a,#0x7f
        movx    @dptr,a
        mov     dptr,#0xee09
l_8460:
        mov     a,#0x01
        movx    @dptr,a
l_8463:
        ret

        .org    0x8464
f_8464:
        mov     r3,#0x01
        clr     a
        mov     r7,a

        .org    0x8468
f_8468:
        mov     dptr,#0x0536
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0x0538
        mov     a,r3
        movx    @dptr,a
        inc     dptr
        mov     a,r2
        movx    @dptr,a
        inc     dptr
        mov     a,r1
        movx    @dptr,a
        mov     dptr,#0x0538
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     a,#0x02
        lcall   f_0ce3
        mov     dptr,#0x053b
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        clr     a
        lcall   f_0ce3
        mov     a,r5
        mov     r7,a
        mov     r6,#0x00
        mov     r3,#0x03
        mov     r2,#0x00
        clr     a
        mov     r5,a
        mov     r4,a
        lcall   f_aeaf
        mov     r5,ar7
        mov     dptr,#0x0536
        movx    a,@dptr
        mov     r7,a
        mov     b,#0x80
        mul     ab
        add     a,#<0x08e0
        mov     dpl,a
        clr     a
        addc    a,#>0x08e0
        mov     dph,a
        mov     b,#0x12
        mov     a,r5
        lcall   c51_offxadd
        movx    a,@dptr
        jz      l_84c6
        ljmp    l_854b
l_84c6:
        mov     a,r7
        mov     b,#0x80
        mul     ab
        add     a,#<0x08e1
        mov     dpl,a
        clr     a
        addc    a,#>0x08e1
        mov     dph,a
        mov     b,#0x12
        mov     a,r5
        lcall   c51_offxadd
        movx    a,@dptr
        jnz     l_854b
        mov     dptr,#0x0536
        movx    a,@dptr
        mov     b,#0x80
        mul     ab
        add     a,#<0x08e2
        mov     dpl,a
        clr     a
        addc    a,#>0x08e2
        mov     dph,a
        mov     b,#0x12
        mov     a,r5
        lcall   c51_offxadd
        movx    a,@dptr
        jnz     l_854b
        mov     a,r7
        mov     b,#0x80
        mul     ab
        add     a,#<0x08e3
        mov     dpl,a
        clr     a
        addc    a,#>0x08e3
        mov     dph,a
        mov     b,#0x12
        mov     a,r5
        lcall   c51_offxadd
        movx    a,@dptr
        mov     dptr,#0x0538
        jnz     l_8516
        sjmp    l_854e
l_8516:
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     a,#0x01
        lcall   f_0ce3
        mov     dptr,#0x0536
        movx    a,@dptr
        mov     b,#0x80
        mul     ab
        add     a,#<0x08e3
        mov     dpl,a
        clr     a
        addc    a,#>0x08e3
        mov     dph,a
        mov     b,#0x12
        mov     a,r5
        lcall   c51_offxadd
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x053b
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     a,r7
        sjmp    l_8566
l_854b:
        mov     dptr,#0x0538
l_854e:
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        clr     a
        lcall   f_0ce3
        mov     dptr,#0x053b
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        clr     a
l_8566:
        lcall   f_0ce3
        ret

        .org    0x856a
f_856a:
        mov     r1,ar5
        clr     a
        mov     a,r7
        mov     b,#0x80
        mul     ab
        add     a,#<0x074c
        mov     dpl,a
        clr     a
        addc    a,#>0x074c
        mov     dph,a
        movx    a,@dptr
        clr     c
        subb    a,#0x04
        jnc     l_8584
        ljmp    l_8662
l_8584:
        mov     r5,#0x04
l_8586:
        mov     a,r7
        mov     b,#0x80
        mul     ab
        add     a,#<0x074c
        mov     dpl,a
        clr     a
        addc    a,#>0x074c
        mov     dph,a
        movx    a,@dptr
        mov     r4,a
        mov     a,r5
        clr     c
        subb    a,r4
        jc      l_859e
        ljmp    l_8662
l_859e:
        mov     a,r7
        mov     b,#0x80
        mul     ab
        add     a,#<0x074a
        mov     dpl,a
        clr     a
        addc    a,#>0x074a
        mov     dph,a
        mov     a,dpl
        add     a,r5
        mov     dpl,a
        clr     a
        addc    a,dph
        mov     dph,a
        movx    a,@dptr
        mov     r4,a
        anl     a,#0xe0
        swap    a
        rrc     a
        anl     a,#0x07
        mov     r3,a
        mov     a,r4
        anl     a,#0x1f
        mov     r6,a
        inc     r5
        mov     a,r3
        xrl     a,r1
        jz      l_85cb
        ljmp    l_865c
l_85cb:
        mov     r4,ar3
        mov     a,r7
        mov     b,#0x2e
        mul     ab
        add     a,#<0x084a
        mov     dpl,a
        clr     a
        addc    a,#>0x084a
        mov     dph,a
        movx    a,@dptr
        mov     r3,a
        mov     a,r7
        mov     b,#0x2e
        mul     ab
        add     a,#<0x084b
        mov     dpl,a
        clr     a
        addc    a,#>0x084b
        mov     dph,a
        mov     a,dpl
        add     a,r3
        mov     dpl,a
        clr     a
        addc    a,dph
        mov     dph,a
        mov     a,r4
        movx    @dptr,a
        mov     a,r7
        mov     b,#0x2e
        mul     ab
        add     a,#<0x084a
        mov     dpl,a
        clr     a
        addc    a,#>0x084a
        mov     dph,a
        movx    a,@dptr
        mov     r4,a
        mov     a,r7
        mov     b,#0x2e
        mul     ab
        add     a,#<0x085a
        mov     dpl,a
        clr     a
        addc    a,#>0x085a
        mov     dph,a
        mov     a,dpl
        add     a,r4
        mov     dpl,a
        clr     a
        addc    a,dph
        mov     dph,a
        mov     a,r5
        movx    @dptr,a
        mov     a,r7
        mov     b,#0x2e
        mul     ab
        add     a,#<0x084a
        mov     dpl,a
        clr     a
        addc    a,#>0x084a
        mov     dph,a
        movx    a,@dptr
        mov     r4,a
        mov     a,r7
        mov     b,#0x2e
        mul     ab
        add     a,#<0x0869
        mov     dpl,a
        clr     a
        addc    a,#>0x0869
        mov     dph,a
        mov     a,dpl
        add     a,r4
        mov     dpl,a
        clr     a
        addc    a,dph
        mov     dph,a
        mov     a,r6
        movx    @dptr,a
        mov     a,r7
        mov     b,#0x2e
        mul     ab
        add     a,#<0x084a
        mov     dpl,a
        clr     a
        addc    a,#>0x084a
        mov     dph,a
        movx    a,@dptr
        inc     a
        movx    @dptr,a
l_865c:
        mov     a,r6
        add     a,r5
        mov     r5,a
        ljmp    l_8586
l_8662:
        ret

        .org    0x8663
f_8663:
        mov     r2,#0x47
        mov     r1,#0xca

        .org    0x8667
f_8667:
        mov     dptr,#0x0ab8
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r7,a
        inc     dptr
        movx    a,@dptr
        orl     a,r7
        mov     r7,a
        mov     r3,#0xff
        mov     a,#0x01

        .org    0x8677
f_8677:
        mov     dptr,#0x04f3
        movx    @dptr,a

        .org    0x867b
cec_send:
        mov     dptr,#0x04ef
        mov     a,r7
        movx    @dptr,a
        inc     dptr
        mov     a,r3
        movx    @dptr,a
        inc     dptr
        mov     a,r2
        movx    @dptr,a
        inc     dptr
        mov     a,r1
        movx    @dptr,a
        clr     a
        mov     r7,a
        mov     dptr,#0x04f4
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        mov     dptr,#0x0af6
        movx    a,@dptr
        jnz     l_8699
        sjmp    l_86a5
l_8699:
        mov     dptr,#0x0acb
        movx    a,@dptr
        jnz     l_86a3
        mov     r7,#0x01
        sjmp    l_86a5
l_86a3:
        clr     a
        mov     r7,a
l_86a5:
        mov     a,r7
        jnz     l_86e1
        mov     dptr,#0x0af5
        movx    @dptr,a
        mov     dptr,#0x04ef
        movx    a,@dptr
        mov     dptr,#0x0ae5
        movx    @dptr,a
        mov     dptr,#0x04f3
        movx    a,@dptr
        mov     r7,a
        mov     r6,#0x00
        mov     r0,#0xe6
        mov     r4,#0x0a
        mov     r5,#0x01
        mov     dptr,#0x04f0
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        lcall   c51_copy
        mov     dptr,#0x04f3
        movx    a,@dptr
        inc     a
        mov     dptr,#0x0af5
        movx    @dptr,a
        inc     dptr
        mov     a,#0x05
        movx    @dptr,a
        lcall   f_d459
        sjmp    l_8716
l_86e1:
        clr     a
        mov     dptr,#0x0aca
        movx    @dptr,a
        mov     dptr,#0x04ef
        movx    a,@dptr
        mov     dptr,#0x0aba
        movx    @dptr,a
        mov     dptr,#0x04f3
        movx    a,@dptr
        mov     r7,a
        mov     r6,#0x00
        mov     r0,#0xbb
        mov     r4,#0x0a
        mov     r5,#0x01
        mov     dptr,#0x04f0
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        lcall   c51_copy
        mov     dptr,#0x04f3
        movx    a,@dptr
        inc     a
        mov     dptr,#0x0aca
        movx    @dptr,a
        inc     dptr
        mov     a,#0x05
        movx    @dptr,a
l_8716:
        mov     dptr,#0x04f4
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        lcall   f_b199
        mov     dptr,#0x04f5
        mov     a,r7
        movx    @dptr,a
        cjne    r7,#0x01,l_8735
        mov     dptr,#0x0aac
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        movx    a,@dptr
        clr     c
        subb    a,#0x05
        jc      l_8735
        clr     a
        movx    @dptr,a
l_8735:
        mov     r7,#0x01
        mov     r6,#0x00
        lcall   delay_ms
        mov     dptr,#0x04f4
        movx    a,@dptr
        mov     r7,a
        clr     c
        subb    a,#0x64
        jnc     l_874a
        inc     dptr
        movx    a,@dptr
        jz      l_8716
l_874a:
        mov     a,r7
        setb    c
        subb    a,#0x64
        jc      l_8759
        mov     r3,#0xff
        mov     r2,#>s_464e
        mov     r1,#<s_464e             ; " CEC SEND DATA OVER TIME"
        lcall   printf
l_8759:
        ret

        .org    0x875a
f_875a:
        mov     dptr,#0x04f9
        mov     a,r5
        movx    @dptr,a
        mov     dptr,#0x04f8
        mov     a,r7
        movx    @dptr,a
        clr     a
        mov     dptr,#0x04fd
        movx    @dptr,a
        mov     dptr,#0x04f9
        movx    a,@dptr
        mov     r6,a
        mov     b,#0x03
        mul     ab
        add     a,#<t_51ce
        mov     dpl,a
        clr     a
        addc    a,#>t_51ce
        mov     dph,a
        clr     a
        movc    a,@a+dptr
        mov     dptr,#0x04fc
        movx    @dptr,a
        mov     a,r6
        mov     b,#0x03
        mul     ab
        add     a,#<s_51cf              ; "p"
        mov     dpl,a
        clr     a
        addc    a,#>s_51cf
        mov     dph,a
        clr     a
        movc    a,@a+dptr
        mov     dptr,#0x04fa
        movx    @dptr,a
        mov     dptr,#0x04f9
        movx    a,@dptr
        mov     b,#0x03
        mul     ab
        add     a,#<t_51d0
        mov     dpl,a
        clr     a
        addc    a,#>t_51d0
        mov     dph,a
        clr     a
        movc    a,@a+dptr
        mov     dptr,#0x04fb
        movx    @dptr,a
        mov     a,r7
        dec     a
        jz      l_8800
        inc     a
        jz      l_87b6
        ljmp    l_884e
l_87b6:
        mov     a,r6
        mov     dptr,#0xe300
        cjne    a,#0x03,l_87c3
        movx    a,@dptr
        anl     a,#0xfc
        movx    @dptr,a
        sjmp    l_87c7
l_87c3:
        movx    a,@dptr
        orl     a,#0x03
        movx    @dptr,a
l_87c7:
        mov     dptr,#0xe7a0
        movx    a,@dptr
        anl     a,#0xfe
        movx    @dptr,a
        orl     a,#0x01
        movx    @dptr,a
        mov     dptr,#0x04fc
        movx    a,@dptr
        mov     dptr,#0xe301
        movx    @dptr,a
        clr     a
        mov     dptr,#0x04fd
        movx    @dptr,a
l_87de:
        mov     r7,#0x01
        mov     r6,#0x00
        lcall   delay_ms
        mov     dptr,#0xe7a5
        movx    a,@dptr
        jb      acc.2,l_87f8
        mov     dptr,#0x04fd
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        movx    a,@dptr
        clr     c
        subb    a,#0x0a
        jc      l_87de
l_87f8:
        lcall   f_bfe0
        mov     dptr,#0xea04
        sjmp    l_884b
l_8800:
        mov     dptr,#0x04f9
        movx    a,@dptr
        mov     dptr,#0xe310
        cjne    a,#0x03,l_8810
        movx    a,@dptr
        anl     a,#0xfc
        movx    @dptr,a
        sjmp    l_8814
l_8810:
        movx    a,@dptr
        orl     a,#0x03
        movx    @dptr,a
l_8814:
        mov     dptr,#0xe7a0
        movx    a,@dptr
        anl     a,#0xfd
        movx    @dptr,a
        orl     a,#0x02
        movx    @dptr,a
        mov     dptr,#0x04fc
        movx    a,@dptr
        mov     dptr,#0xe311
        movx    @dptr,a
        clr     a
        mov     dptr,#0x04fd
        movx    @dptr,a
l_882b:
        mov     r7,#0x01
        mov     r6,#0x00
        lcall   delay_ms
        mov     dptr,#0xe7a5
        movx    a,@dptr
        jb      acc.6,l_8845
        mov     dptr,#0x04fd
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        movx    a,@dptr
        clr     c
        subb    a,#0x0a
        jc      l_882b
l_8845:
        lcall   f_bfe0
        mov     dptr,#0xea06
l_884b:
        mov     a,#0xc6
        movx    @dptr,a
l_884e:
        ret

        .org    0x884f
f_884f:
        mov     r0,#0x0b
        mov     r4,#0x05
        mov     r5,#0x01
        mov     r3,#0xff
        mov     r2,#>t_ad0a
        mov     r1,#<t_ad0a
        mov     r6,#0x00
        mov     r7,#0x02
        lcall   c51_copy
        mov     r0,#0x0d
        mov     r4,#0x05
        mov     r5,#0x01
        mov     r3,#0xff
        mov     r2,#>t_ad0c
        mov     r1,#<t_ad0c
        mov     r6,#0x00
        mov     r7,#0x02
        lcall   c51_copy
        mov     dptr,#0x0561
        mov     a,#0x01
        movx    @dptr,a
        inc     dptr
        mov     a,#0x05
        movx    @dptr,a
        inc     dptr
        mov     a,#0x0d
        movx    @dptr,a
        mov     r3,#0x01
        mov     r2,#0x05
        mov     r1,#0x0b
        mov     r5,#0x04
        clr     a
        mov     r7,a
        lcall   f_9ee8
        mov     dptr,#0x0561
        mov     a,#0x01
        movx    @dptr,a
        inc     dptr
        mov     a,#0x05
        movx    @dptr,a
        inc     dptr
        mov     a,#0x0e
        movx    @dptr,a
        mov     r3,#0x01
        mov     r2,#0x05
        mov     r1,#0x0c
        mov     r5,#0x04
        mov     r7,#0x01
        lcall   f_9ee8
        mov     dptr,#0x050d
        movx    a,@dptr
        clr     c
        subb    a,#0x03
        jnc     l_88b7
        ljmp    l_8942
l_88b7:
        inc     dptr
        movx    a,@dptr
        subb    a,#0x03
        jnc     l_88c0
        ljmp    l_8942
l_88c0:
        mov     dptr,#0x050c
        movx    a,@dptr
        mov     r7,a
        add     a,#<0x07ca
        mov     dpl,a
        clr     a
        addc    a,#>0x07ca
        mov     dph,a
        movx    a,@dptr
        mov     r6,a
        mov     dptr,#0x050b
        movx    a,@dptr
        mov     r5,a
        add     a,#<0x074a
        mov     dpl,a
        clr     a
        addc    a,#>0x074a
        mov     dph,a
        movx    a,@dptr
        anl     a,r6
        mov     r6,a
        mov     a,#0x4a
        add     a,r5
        mov     dpl,a
        clr     a
        addc    a,#0x07
        mov     dph,a
        mov     a,r6
        movx    @dptr,a
        mov     a,#0xcb
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#0x07
        mov     dph,a
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x050b
        movx    a,@dptr
        mov     r5,a
        add     a,#<0x074b
        mov     dpl,a
        clr     a
        addc    a,#>0x074b
        mov     dph,a
        movx    a,@dptr
        anl     a,r7
        mov     r6,a
        mov     a,#0x4b
        add     a,r5
        mov     dpl,a
        clr     a
        addc    a,#0x07
        mov     dph,a
        mov     a,r6
        movx    @dptr,a
        mov     dptr,#0x050c
        movx    a,@dptr
        add     a,#<0x07cc
        mov     dpl,a
        clr     a
        addc    a,#>0x07cc
        mov     dph,a
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x050b
        movx    a,@dptr
        mov     r5,a
        add     a,#<0x074c
        mov     dpl,a
        clr     a
        addc    a,#>0x074c
        mov     dph,a
        movx    a,@dptr
        anl     a,r7
        mov     r7,a
        mov     a,#0x4c
        add     a,r5
        mov     dpl,a
        clr     a
        addc    a,#0x07
        mov     dph,a
        mov     a,r7
        movx    @dptr,a
l_8942:
        ret

        .org    0x8943
f_8943:
        mov     r5,ar7
        mov     dptr,#0xeb1e
        movx    a,@dptr
        anl     a,#0xf7
        movx    @dptr,a
        orl     a,#0x04
        movx    @dptr,a
        mov     dptr,#0xee1e
        movx    a,@dptr
        anl     a,#0xf7
        movx    @dptr,a
        orl     a,#0x04
        movx    @dptr,a
        mov     dptr,#0xeb01
        mov     a,#0x09
        movx    @dptr,a
        mov     dptr,#0xee01
        movx    @dptr,a
        mov     dptr,#0xf232
        movx    a,@dptr
        orl     a,#0xa0
        movx    @dptr,a
        anl     a,#0xbf
        movx    @dptr,a
        mov     dptr,#0xf215
        movx    a,@dptr
        orl     a,#0x05
        movx    @dptr,a
        anl     a,#0xfd
        movx    @dptr,a
        mov     dptr,#0xf332
        movx    a,@dptr
        orl     a,#0xa0
        movx    @dptr,a
        anl     a,#0xbf
        movx    @dptr,a
        mov     dptr,#0xf315
        movx    a,@dptr
        orl     a,#0x05
        movx    @dptr,a
        anl     a,#0xfd
        movx    @dptr,a
        mov     dptr,#0xf219
        movx    a,@dptr
        orl     a,#0x01
        movx    @dptr,a
        mov     dptr,#0xf319
        movx    a,@dptr
        orl     a,#0x01
        movx    @dptr,a
        mov     dptr,#0xeb06
        movx    a,@dptr
        anl     a,#0x7f
        movx    @dptr,a
        mov     dptr,#0xee06
        movx    a,@dptr
        anl     a,#0x7f
        movx    @dptr,a
        mov     a,r5
        add     a,#0xfe
        jz      l_89da
        add     a,#0x02
        jz      l_89b3
        ljmp    l_8a34
l_89b3:
        mov     dptr,#0xebc9
        movx    a,@dptr
        anl     a,#0xfe
        movx    @dptr,a
        mov     dptr,#0xeec9
        movx    a,@dptr
        anl     a,#0xfe
        movx    @dptr,a
        mov     dptr,#0xebcf
        mov     a,#0xff
        movx    @dptr,a
        mov     dptr,#0xeecf
        movx    @dptr,a
        mov     dptr,#0xeb1d
        movx    a,@dptr
        anl     a,#0xfd
        movx    @dptr,a
        mov     dptr,#0xee1d
        movx    a,@dptr
        orl     a,#0x02
        movx    @dptr,a
        ret
l_89da:
        mov     dptr,#0xf231
        mov     a,#0x24
        movx    @dptr,a
        mov     dptr,#0xf331
        movx    @dptr,a
        mov     dptr,#0xebcf
        mov     a,#0xff
        movx    @dptr,a
        mov     dptr,#0xeecf
        movx    @dptr,a
        mov     dptr,#0xeb1d
        movx    a,@dptr
        anl     a,#0xfd
        movx    @dptr,a
        mov     dptr,#0xee1d
        movx    a,@dptr
        orl     a,#0x02
        movx    @dptr,a
        mov     dptr,#0xf233
        movx    a,@dptr
        orl     a,#0x02
        movx    @dptr,a
        mov     dptr,#0xf239
        movx    a,@dptr
        orl     a,#0x01
        movx    @dptr,a
        mov     dptr,#0xf333
        movx    a,@dptr
        orl     a,#0x02
        movx    @dptr,a
        mov     dptr,#0xf339
        movx    a,@dptr
        orl     a,#0x01
        movx    @dptr,a
        mov     dptr,#0xeba4
        movx    a,@dptr
        orl     a,#0x80
        movx    @dptr,a
        mov     dptr,#0xeea4
        movx    a,@dptr
        orl     a,#0x80
        movx    @dptr,a
        mov     dptr,#0xeb78
        movx    a,@dptr
        anl     a,#0xef
        movx    @dptr,a
        mov     dptr,#0xee78
        movx    a,@dptr
        anl     a,#0xef
        movx    @dptr,a
l_8a34:
        ret

        .org    0x8a35
tx_print_freq:
        mov     dptr,#0x04f8
        mov     a,r7
        movx    @dptr,a
        clr     a
        inc     dptr
        movx    @dptr,a
        mov     dptr,#0x04f8
        movx    a,@dptr
        add     a,#<tx_source
        mov     dpl,a
        clr     a
        addc    a,#>tx_source
        mov     dph,a
        movx    a,@dptr
        mov     r7,a
        lcall   f_ce65
        mov     dptr,#0x04fa
        lcall   c51_lstxdata
        mov     dptr,#0x04f8
        movx    a,@dptr
        add     a,#<tx_source
        mov     dpl,a
        clr     a
        addc    a,#>tx_source
        mov     dph,a
        movx    a,@dptr
        add     a,#<rx_scdc
        mov     dpl,a
        clr     a
        addc    a,#>rx_scdc
        mov     dph,a
        movx    a,@dptr
        jnb     acc.1,l_8a89
        mov     dptr,#0x04fa
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     r0,#0x02
        lcall   f_0e3c
        mov     dptr,#0x04fa
        lcall   c51_lstxdata
l_8a89:
        mov     r7,#0x00
        mov     r6,#0x71
        mov     r5,#0x02
        mov     r4,#0x00
        mov     dptr,#0x04fa
        movx    a,@dptr
        mov     r0,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r3,a
        clr     c
        lcall   f_0e18
        jnc     l_8aac
        clr     a
        mov     dptr,#0x04f9
        movx    @dptr,a
        sjmp    l_8af7
l_8aac:
        mov     r7,#0x20
        mov     r6,#0x30
        mov     r5,#0x05
        mov     r4,#0x00
        mov     dptr,#0x04fa
        movx    a,@dptr
        mov     r0,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r3,a
        clr     c
        lcall   f_0e18
        jnc     l_8ad0
        mov     dptr,#0x04f9
        mov     a,#0x01
        movx    @dptr,a
        sjmp    l_8af7
l_8ad0:
        mov     r7,#0x80
        mov     r6,#0x1a
        mov     r5,#0x06
        mov     r4,#0x00
        mov     dptr,#0x04fa
        movx    a,@dptr
        mov     r0,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r3,a
        clr     c
        lcall   f_0e18
        mov     dptr,#0x04f9
        jnc     l_8af4
        mov     a,#0x02
        movx    @dptr,a
        sjmp    l_8af7
l_8af4:
        mov     a,#0x03
        movx    @dptr,a
l_8af7:
        mov     r3,#0xff
        mov     r2,#>s_2808
        mov     r1,#<s_2808             ; "TX%bx Fre=%ld"
        mov     dptr,#0x04f8
        movx    a,@dptr
        mov     dptr,#0x0721
        movx    @dptr,a
        mov     dptr,#0x04fa
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0722
        lcall   c51_lstxdata
        lcall   printf
        mov     dptr,#0x04f9
        movx    a,@dptr
        mov     r7,a
        ret

        .org    0x8b22
f_8b22:
        mov     dptr,#0x04ee
        mov     a,r7
        movx    @dptr,a
        clr     a
        inc     dptr
        movx    @dptr,a
        mov     a,r5
        cjne    a,#0x01,l_8b5a
        mov     dptr,#0x04ee
        movx    a,@dptr
        mov     r3,a
        add     a,acc
        add     a,acc
        add     a,#<0x0b5c
        mov     dpl,a
        clr     a
        addc    a,#>0x0b5c
        mov     dph,a
        lcall   c51_lstkxdata
        .db     0x00,0x00,0x00,0x00
        mov     a,#0x64
        add     a,r3
        mov     dpl,a
        clr     a
        addc    a,#0x0b
        mov     dph,a
        clr     a
        movx    @dptr,a
        mov     dptr,#0x04ee
        movx    a,@dptr
        ljmp    l_8be1
l_8b5a:
        mov     dptr,#0x04ee
        movx    a,@dptr
        mov     b,#0x04
        mul     ab
        add     a,#0x5c
        mov     r1,a
        mov     a,#0x0b
        addc    a,b
        mov     r2,a
        mov     r3,#0x01
        movx    a,@dptr
        add     a,acc
        add     a,#<0x0b58
        mov     dpl,a
        clr     a
        addc    a,#>0x0b58
        mov     dph,a
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        lcall   elapsed
        mov     a,r7
        jnz     l_8b86
        ljmp    l_8c07
l_8b86:
        mov     dptr,#tick
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x04ee
        movx    a,@dptr
        mov     r3,a
        add     a,acc
        add     a,acc
        add     a,#<0x0b5c
        mov     dpl,a
        clr     a
        addc    a,#>0x0b5c
        mov     dph,a
        lcall   c51_lstxdata
        mov     a,#0x64
        add     a,r3
        mov     dpl,a
        clr     a
        addc    a,#0x0b
        mov     dph,a
        movx    a,@dptr
        jnz     l_8bf2
        mov     r7,ar3
        lcall   tx_has_hpd
        cjne    r7,#0x01,l_8bc2
        clr     a
        mov     r7,a
        sjmp    l_8bc4
l_8bc2:
        mov     r7,#0x01
l_8bc4:
        lcall   f_cefb
        mov     dptr,#0x04ee
        movx    a,@dptr
        mov     r7,a
        lcall   tx_stop
        mov     dptr,#0x04ee
        movx    a,@dptr
        mov     r7,a
        add     a,#<0x0b64
        mov     dpl,a
        clr     a
        addc    a,#>0x0b64
        mov     dph,a
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        mov     a,r7
l_8be1:
        add     a,acc
        add     a,#<0x0b58
        mov     dpl,a
        clr     a
        addc    a,#>0x0b58
        mov     dph,a
        clr     a
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        sjmp    l_8c07
l_8bf2:
        mov     dptr,#0x04ef
        mov     a,#0x01
        movx    @dptr,a
        mov     dptr,#0x04ee
        movx    a,@dptr
        add     a,#<0x0b64
        mov     dpl,a
        clr     a
        addc    a,#>0x0b64
        mov     dph,a
        clr     a
        movx    @dptr,a
l_8c07:
        mov     dptr,#0x04ef
        movx    a,@dptr
        mov     r7,a
        ret

        .org    0x8c0d
f_8c0d:
        mov     dptr,#0x0506
        lcall   c51_lstxdata
        mov     dptr,#0x050a
        mov     a,r3
        movx    @dptr,a
        inc     dptr
        mov     a,r2
        movx    @dptr,a
        inc     dptr
        mov     a,r1
        movx    @dptr,a
        inc     dptr
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        mov     r6,ar4
        mov     r0,#0x05
l_8c28:
        xch     a,r6
        clr     c
        rrc     a
        xch     a,r6
        rrc     a
        djnz    r0,l_8c28
        mov     dptr,#0x0510
        movx    @dptr,a
        mov     a,r5
        anl     a,#0x1f
        inc     dptr
        movx    @dptr,a
        clr     a
        mov     dptr,#0x050f
        movx    @dptr,a
l_8c3d:
        mov     dptr,#0x0510
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x050f
        movx    a,@dptr
        clr     c
        subb    a,r7
        jnc     l_8c9b
        mov     dptr,#0x0506
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        inc     dptr
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x0519
        mov     a,#0x20
        movx    @dptr,a
        lcall   f_9e3a
        mov     dptr,#0x0506
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        add     a,#0x20
        mov     r7,a
        clr     a
        addc    a,r6
        mov     r6,a
        clr     a
        addc    a,r5
        mov     r5,a
        clr     a
        addc    a,r4
        mov     r4,a
        mov     dptr,#0x0506
        lcall   c51_lstxdata
        mov     dptr,#0x050b
        clr     a
        mov     b,#0x20
        lcall   c51_iildx
        mov     dptr,#0x050f
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        sjmp    l_8c3d
l_8c9b:
        mov     dptr,#0x050a
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x0511
        movx    a,@dptr
        mov     dptr,#0x0519
        movx    @dptr,a
        mov     dptr,#0x0506
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        lcall   f_9e3a
        mov     dptr,#0x0506
        movx    a,@dptr
        mov     r0,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r3,a
        mov     dptr,#0x0511
        movx    a,@dptr
        mov     r7,a
        clr     a
        mov     r4,a
        mov     r5,a
        mov     r6,a
        mov     a,r3
        add     a,r7
        mov     r7,a
        mov     a,r6
        addc    a,r2
        mov     r6,a
        mov     a,r5
        addc    a,r1
        mov     r5,a
        mov     a,r4
        addc    a,r0
        mov     r4,a
        mov     dptr,#0x0506
        lcall   c51_lstxdata
        mov     dptr,#0x0511
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x050b
        clr     a
        mov     b,r7
        ljmp    c51_iildx

        .org    0x8cf6
f_8cf6:
        mov     dptr,#0x0516
        lcall   c51_lstxdata
        mov     dptr,#0x051a
        mov     a,r3
        movx    @dptr,a
        inc     dptr
        mov     a,r2
        movx    @dptr,a
        inc     dptr
        mov     a,r1
        movx    @dptr,a
        inc     dptr
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        mov     r6,ar4
        mov     r0,#0x05
l_8d11:
        xch     a,r6
        clr     c
        rrc     a
        xch     a,r6
        rrc     a
        djnz    r0,l_8d11
        mov     dptr,#0x0520
        movx    @dptr,a
        mov     a,r5
        anl     a,#0x1f
        inc     dptr
        movx    @dptr,a
        clr     a
        mov     dptr,#0x051f
        movx    @dptr,a
l_8d26:
        mov     dptr,#0x0520
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x051f
        movx    a,@dptr
        clr     c
        subb    a,r7
        jnc     l_8d84
        mov     dptr,#0x0516
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        inc     dptr
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x0529
        mov     a,#0x20
        movx    @dptr,a
        lcall   f_9a14
        mov     dptr,#0x0516
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        add     a,#0x20
        mov     r7,a
        clr     a
        addc    a,r6
        mov     r6,a
        clr     a
        addc    a,r5
        mov     r5,a
        clr     a
        addc    a,r4
        mov     r4,a
        mov     dptr,#0x0516
        lcall   c51_lstxdata
        mov     dptr,#0x051b
        clr     a
        mov     b,#0x20
        lcall   c51_iildx
        mov     dptr,#0x051f
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        sjmp    l_8d26
l_8d84:
        mov     dptr,#0x051a
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x0521
        movx    a,@dptr
        mov     dptr,#0x0529
        movx    @dptr,a
        mov     dptr,#0x0516
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        lcall   f_9a14
        mov     dptr,#0x0516
        movx    a,@dptr
        mov     r0,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r3,a
        mov     dptr,#0x0521
        movx    a,@dptr
        mov     r7,a
        clr     a
        mov     r4,a
        mov     r5,a
        mov     r6,a
        mov     a,r3
        add     a,r7
        mov     r7,a
        mov     a,r6
        addc    a,r2
        mov     r6,a
        mov     a,r5
        addc    a,r1
        mov     r5,a
        mov     a,r4
        addc    a,r0
        mov     r4,a
        mov     dptr,#0x0516
        lcall   c51_lstxdata
        mov     dptr,#0x0521
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x051b
        clr     a
        mov     b,r7
        ljmp    c51_iildx

        .org    0x8ddf
f_8ddf:
        mov     r6,ar7
        mov     a,r6
        mov     dptr,#t_e642
        movc    a,@a+dptr
        mov     r7,a
        lcall   f_cc5f
        mov     a,r6
        mov     dptr,#t_e662
        movc    a,@a+dptr
        mov     r7,a
        lcall   f_cc93
        mov     a,r6
        mov     dptr,#t_e842
        movc    a,@a+dptr
        mov     r7,a
        lcall   f_db6d
        mov     a,r6
        mov     dptr,#t_e862
        movc    a,@a+dptr
        mov     r7,a
        lcall   f_db84
        mov     a,r6
        mov     dptr,#t_e882
        movc    a,@a+dptr
        mov     r7,a
        lcall   f_db9b
        mov     a,r6
        mov     dptr,#t_e8a2
        movc    a,@a+dptr
        mov     r7,a
        lcall   f_dbb2
        mov     a,r6
        mov     dptr,#t_e642
        movc    a,@a+dptr
        mov     r7,a
        lcall   f_ccc7
        mov     a,r6
        mov     dptr,#t_e662
        movc    a,@a+dptr
        mov     r7,a
        lcall   f_ccfb
        mov     a,r6
        mov     dptr,#t_e7a2
        movc    a,@a+dptr
        mov     r7,a
        lcall   f_dab5
        mov     a,r6
        mov     dptr,#t_e7c2
        movc    a,@a+dptr
        mov     r7,a
        lcall   f_dacc
        mov     a,r6
        mov     dptr,#t_e7e2
        movc    a,@a+dptr
        mov     r7,a
        lcall   f_dae3
        mov     a,r6
        mov     dptr,#t_e802
        movc    a,@a+dptr
        mov     r7,a
        lcall   f_dafa
        mov     a,r6
        mov     dptr,#t_e822
        movc    a,@a+dptr
        mov     r7,a
        lcall   f_dbc9
        mov     a,r6
        mov     dptr,#t_e602
        movc    a,@a+dptr
        mov     r7,a
        lcall   f_d346
        mov     a,r6
        mov     dptr,#t_e622
        movc    a,@a+dptr
        mov     r7,a
        lcall   f_d370
        mov     a,r6
        mov     dptr,#t_e682
        movc    a,@a+dptr
        mov     r7,a
        lcall   f_cd2f
        mov     a,r6
        mov     dptr,#t_e6a2
        movc    a,@a+dptr
        mov     r7,a
        lcall   f_cd63
        mov     a,r6
        mov     dptr,#t_e8e2
        movc    a,@a+dptr
        mov     r7,a
        lcall   f_dbe0
        mov     a,r6
        mov     dptr,#t_e902
        movc    a,@a+dptr
        mov     r7,a
        lcall   f_dbf7
        mov     a,r6
        mov     dptr,#t_e922
        movc    a,@a+dptr
        mov     r7,a
        lcall   f_dc0e
        mov     a,r6
        mov     dptr,#t_e942
        movc    a,@a+dptr
        mov     r7,a
        lcall   f_dc25
        mov     a,r6
        mov     dptr,#t_e9e2
        movc    a,@a+dptr
        mov     r7,a
        lcall   f_db11
        mov     a,r6
        mov     dptr,#t_ea02
        movc    a,@a+dptr
        mov     r7,a
        lcall   f_db28
        mov     a,r6
        mov     dptr,#t_ea22
        movc    a,@a+dptr
        mov     r7,a
        lcall   f_db3f
        mov     a,r6
        mov     dptr,#t_ea42
        movc    a,@a+dptr
        mov     r7,a
        ljmp    l_db56

        .org    0x8ec2
f_8ec2:
        mov     r4,ar7
        mov     a,r5
        jnz     l_8f33
        mov     a,r4
        dec     a
        jz      l_8ee0
        dec     a
        jz      l_8eef
        dec     a
        jz      l_8f12
        add     a,#0x03
        jnz     l_8f33
        mov     dptr,#0xe25d
        movx    a,@dptr
        anl     a,#0x9f
        movx    @dptr,a
        orl     a,#0x20
        sjmp    l_8ee9
l_8ee0:
        mov     dptr,#0xe25d
        movx    a,@dptr
        anl     a,#0x9f
        movx    @dptr,a
        orl     a,#0x40
l_8ee9:
        movx    @dptr,a
        anl     a,#0x7f
        movx    @dptr,a
        sjmp    l_8f33
l_8eef:
        mov     dptr,#0xe25d
        movx    a,@dptr
        anl     a,#0x9f
        movx    @dptr,a
        orl     a,#0x80
        movx    @dptr,a
        mov     dptr,#0xe27d
        movx    a,@dptr
        mov     r7,a
        anl     a,#0xe0
        jnz     l_8f06
        mov     a,r7
        orl     a,#0x80
        movx    @dptr,a
l_8f06:
        mov     dptr,#0xe27c
        movx    a,@dptr
        anl     a,#0x1f
        movx    @dptr,a
        orl     a,#0x20
        movx    @dptr,a
        sjmp    l_8f33
l_8f12:
        mov     dptr,#0xe25d
        movx    a,@dptr
        anl     a,#0x9f
        movx    @dptr,a
        orl     a,#0x80
        movx    @dptr,a
        mov     dptr,#0xe27d
        movx    a,@dptr
        mov     r7,a
        anl     a,#0xe0
        jnz     l_8f29
        mov     a,r7
        orl     a,#0x80
        movx    @dptr,a
l_8f29:
        mov     dptr,#0xe27c
        movx    a,@dptr
        anl     a,#0x1f
        movx    @dptr,a
        orl     a,#0x40
        movx    @dptr,a
l_8f33:
        mov     a,r5
        xrl     a,#0x01
        jnz     l_8fa2
        mov     a,r4
        dec     a
        jz      l_8f68
        dec     a
        jz      l_8f8a
        dec     a
        jz      l_8f95
        add     a,#0x03
        jnz     l_8fa2
        mov     dptr,#0xe27d
        movx    a,@dptr
        anl     a,#0x9f
        movx    @dptr,a
        orl     a,#0x80
        movx    @dptr,a
        mov     dptr,#0xe25d
        movx    a,@dptr
        mov     r7,a
        anl     a,#0xe0
        jnz     l_8f5d
        mov     a,r7
        orl     a,#0x80
        movx    @dptr,a
l_8f5d:
        mov     dptr,#0xe25c
        movx    a,@dptr
        anl     a,#0x1f
        movx    @dptr,a
        orl     a,#0x20
        movx    @dptr,a
        ret
l_8f68:
        mov     dptr,#0xe27d
        movx    a,@dptr
        anl     a,#0x9f
        movx    @dptr,a
        orl     a,#0x80
        movx    @dptr,a
        mov     dptr,#0xe25d
        movx    a,@dptr
        mov     r7,a
        anl     a,#0xe0
        jnz     l_8f7f
        mov     a,r7
        orl     a,#0x80
        movx    @dptr,a
l_8f7f:
        mov     dptr,#0xe25c
        movx    a,@dptr
        anl     a,#0x1f
        movx    @dptr,a
        orl     a,#0x40
        movx    @dptr,a
        ret
l_8f8a:
        mov     dptr,#0xe27d
        movx    a,@dptr
        anl     a,#0x9f
        movx    @dptr,a
        orl     a,#0x20
        sjmp    l_8f9e
l_8f95:
        mov     dptr,#0xe27d
        movx    a,@dptr
        anl     a,#0x9f
        movx    @dptr,a
        orl     a,#0x40
l_8f9e:
        movx    @dptr,a
        anl     a,#0x7f
        movx    @dptr,a
l_8fa2:
        ret

        .org    0x8fa3
f_8fa3:
        mov     a,r7
        dec     a
        jz      l_8fe9
        dec     a
        jz      l_901b
        dec     a
        jnz     l_8fb0
        ljmp    l_904d
l_8fb0:
        add     a,#0x03
        jz      l_8fb7
        ljmp    l_907e
l_8fb7:
        mov     dptr,#0xe110
        movx    a,@dptr
        anl     a,#0xef
        movx    @dptr,a
        mov     dptr,#0xe170
        movx    a,@dptr
        anl     a,#0x8f
        movx    @dptr,a
        mov     dptr,#0xe172
        movx    a,@dptr
        anl     a,#0xfe
        movx    @dptr,a
        mov     r7,#0x02
        mov     r6,#0x00
        lcall   delay_ms
        mov     dptr,#0xe110
        movx    a,@dptr
        orl     a,#0x10
        movx    @dptr,a
        mov     dptr,#0xe170
        movx    a,@dptr
        orl     a,#0x70
        movx    @dptr,a
        mov     dptr,#0xe172
        movx    a,@dptr
        orl     a,#0x01
        movx    @dptr,a
        ret
l_8fe9:
        mov     dptr,#0xe111
        movx    a,@dptr
        anl     a,#0xef
        movx    @dptr,a
        mov     dptr,#0xe170
        movx    a,@dptr
        anl     a,#0xf8
        movx    @dptr,a
        mov     dptr,#0xe172
        movx    a,@dptr
        anl     a,#0xfd
        movx    @dptr,a
        mov     r7,#0x02
        mov     r6,#0x00
        lcall   delay_ms
        mov     dptr,#0xe111
        movx    a,@dptr
        orl     a,#0x10
        movx    @dptr,a
        mov     dptr,#0xe170
        movx    a,@dptr
        orl     a,#0x07
        movx    @dptr,a
        mov     dptr,#0xe172
        movx    a,@dptr
        orl     a,#0x02
        movx    @dptr,a
        ret
l_901b:
        mov     dptr,#0xe112
        movx    a,@dptr
        anl     a,#0xef
        movx    @dptr,a
        mov     dptr,#0xe171
        movx    a,@dptr
        anl     a,#0xf8
        movx    @dptr,a
        mov     dptr,#0xe172
        movx    a,@dptr
        anl     a,#0xfb
        movx    @dptr,a
        mov     r7,#0x02
        mov     r6,#0x00
        lcall   delay_ms
        mov     dptr,#0xe112
        movx    a,@dptr
        orl     a,#0x10
        movx    @dptr,a
        mov     dptr,#0xe171
        movx    a,@dptr
        orl     a,#0x07
        movx    @dptr,a
        mov     dptr,#0xe172
        movx    a,@dptr
        orl     a,#0x04
        movx    @dptr,a
        ret
l_904d:
        mov     dptr,#0xe113
        movx    a,@dptr
        anl     a,#0xef
        movx    @dptr,a
        mov     dptr,#0xe171
        movx    a,@dptr
        anl     a,#0x8f
        movx    @dptr,a
        mov     dptr,#0xe172
        movx    a,@dptr
        anl     a,#0xf7
        movx    @dptr,a
        mov     r7,#0x02
        mov     r6,#0x00
        lcall   delay_ms
        mov     dptr,#0xe113
        movx    a,@dptr
        orl     a,#0x10
        movx    @dptr,a
        mov     dptr,#0xe171
        movx    a,@dptr
        orl     a,#0x70
        movx    @dptr,a
        mov     dptr,#0xe172
        movx    a,@dptr
        orl     a,#0x08
        movx    @dptr,a
l_907e:
        ret

        .org    0x907f
f_907f:
        clr     a
        mov     dptr,#0x04f3
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        mov     a,r7
        jnz     l_90ac
        mov     r7,#0x05
        lcall   gpio_read
        mov     a,r7
        jnz     l_9098
        mov     dptr,#0x04f4
        inc     a
        movx    @dptr,a
        sjmp    l_90f2
l_9098:
        mov     r7,#0x05
        lcall   gpio_read
        mov     a,r7
        jnz     l_90a2
        sjmp    l_90c8
l_90a2:
        mov     r7,#0xff
        lcall   gpio_read
        mov     a,r7
        jnz     l_90f2
        sjmp    l_90da
l_90ac:
        clr     a
        mov     r5,a
        mov     r7,#0xff
        lcall   f_d6e1
        mov     a,r7
        jz      l_90be
        mov     dptr,#0x04f4
        mov     a,#0x01
        movx    @dptr,a
        sjmp    l_90f2
l_90be:
        clr     a
        mov     r5,a
        mov     r7,#0xff
        lcall   f_d6e1
        mov     a,r7
        jz      l_90d0
l_90c8:
        mov     dptr,#0x04f4
        mov     a,#0x02
        movx    @dptr,a
        sjmp    l_90f2
l_90d0:
        clr     a
        mov     r5,a
        mov     r7,#0xff
        lcall   f_d6e1
        mov     a,r7
        jz      l_90e2
l_90da:
        mov     dptr,#0x04f4
        mov     a,#0x11
        movx    @dptr,a
        sjmp    l_90f2
l_90e2:
        clr     a
        mov     r5,a
        mov     r7,#0xff
        lcall   f_d6e1
        mov     a,r7
        jz      l_90f2
        mov     dptr,#0x04f4
        mov     a,#0x12
        movx    @dptr,a
l_90f2:
        mov     dptr,#0x04f4
        movx    a,@dptr
        mov     r7,a
        jz      l_913b
        mov     dptr,#0x0ba2
        movx    a,@dptr
        mov     r6,a
        mov     a,r7
        xrl     a,r6
        jz      l_9154
        inc     dptr
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        add     a,#0xc8
        mov     r7,a
        clr     a
        addc    a,r6
        mov     r6,a
        clr     a
        addc    a,r5
        mov     r5,a
        clr     a
        addc    a,r4
        mov     r4,a
        mov     dptr,#tick
        movx    a,@dptr
        mov     r0,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r3,a
        clr     c
        lcall   f_0e18
        jc      l_9154
        mov     dptr,#0x04f4
        movx    a,@dptr
        mov     dptr,#0x0ba2
        movx    @dptr,a
        mov     dptr,#0x04f3
        movx    @dptr,a
        sjmp    l_9154
l_913b:
        clr     a
        mov     dptr,#0x0ba2
        movx    @dptr,a
        mov     dptr,#tick
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0ba3
        lcall   c51_lstxdata
l_9154:
        mov     dptr,#0x04f3
        movx    a,@dptr
        mov     r7,a
        ret

        .org    0x915a
f_915a:
        mov     dptr,#0x050e
        mov     a,r5
        movx    @dptr,a
        mov     dptr,#0x050d
        mov     a,r7
        movx    @dptr,a
        clr     a
        mov     dptr,#0x0514
        movx    @dptr,a
        lcall   f_a480
        clr     a
        mov     dptr,#0x050f
        movx    @dptr,a
l_9171:
        mov     dptr,#0x050d
        movx    a,@dptr
        mov     r7,a
        mov     b,#0x2e
        mul     ab
        add     a,#<0x084a
        mov     dpl,a
        clr     a
        addc    a,#>0x084a
        mov     dph,a
        movx    a,@dptr
        mov     r6,a
        mov     dptr,#0x050f
        movx    a,@dptr
        mov     r5,a
        clr     c
        subb    a,r6
        jc      l_9191
        ljmp    l_922f
l_9191:
        mov     a,r7
        mov     b,#0x2e
        mul     ab
        add     a,#<0x084b
        mov     dpl,a
        clr     a
        addc    a,#>0x084b
        mov     dph,a
        mov     a,dpl
        add     a,r5
        mov     dpl,a
        clr     a
        addc    a,dph
        mov     dph,a
        movx    a,@dptr
        xrl     a,#0x07
        jnz     l_9226
        mov     dptr,#0x050f
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x050d
        movx    a,@dptr
        mov     r6,a
        mov     b,#0x2e
        mul     ab
        add     a,#<0x085a
        mov     dpl,a
        clr     a
        addc    a,#>0x085a
        mov     dph,a
        mov     a,dpl
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,dph
        mov     dph,a
        movx    a,@dptr
        mov     r5,a
        mov     a,r6
        mov     b,#0x80
        mul     ab
        add     a,#<0x074a
        mov     dpl,a
        clr     a
        addc    a,#>0x074a
        mov     dph,a
        mov     a,dpl
        add     a,r5
        mov     dpl,a
        clr     a
        addc    a,dph
        mov     dph,a
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x050e
        movx    a,@dptr
        mov     r6,a
        mov     a,r7
        cjne    a,ar6,l_9226
        mov     dptr,#0x050d
        movx    a,@dptr
        mov     r7,a
        mov     a,r5
        inc     a
        mov     r5,a
        lcall   f_98b0
        mov     dptr,#0x0510
        lcall   c51_lstxdata
        mov     r7,#0x00
        mov     r6,#0xd0
        mov     r5,#0x46
        mov     r4,#0x00
        mov     dptr,#0x0510
        movx    a,@dptr
        mov     r0,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r3,a
        clr     c
        lcall   f_0e18
        jnz     l_9226
        mov     dptr,#0x0514
        inc     a
        movx    @dptr,a
l_9226:
        mov     dptr,#0x050f
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        ljmp    l_9171
l_922f:
        mov     dptr,#0x0514
        movx    a,@dptr
        mov     r7,a
        ret

        .org    0x9235
f_9235:
        mov     dptr,#0x0530
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0x0532
        mov     a,r3
        movx    @dptr,a
        mov     dptr,#0x0531
        mov     a,r5
        movx    @dptr,a
        mov     r7,a
        mov     r6,#0x00
        mov     r3,#0x03
        mov     r2,#0x00
        clr     a
        mov     r5,a
        mov     r4,a
        lcall   f_aeaf
        mov     dptr,#0x0531
        mov     a,r7
        movx    @dptr,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     r6,#0x00
        mov     r3,#0x03
        mov     r2,#0x00
        clr     a
        mov     r5,a
        mov     r4,a
        lcall   f_aeaf
        mov     dptr,#0x0532
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0x0530
        movx    a,@dptr
        mov     b,#0x80
        mul     ab
        add     a,#0xe0
        mov     r1,a
        mov     a,#0x08
        addc    a,b
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     b,#0x12
        mul     ab
        add     a,r1
        mov     r1,a
        mov     a,r2
        addc    a,b
        mov     r2,a
        mov     dptr,#0x0533
        mov     a,#0x01
        movx    @dptr,a
        inc     dptr
        mov     a,r2
        movx    @dptr,a
        inc     dptr
        mov     a,r1
        movx    @dptr,a
        mov     dptr,#0x0530
        movx    a,@dptr
        mov     b,#0x80
        mul     ab
        add     a,#0xe0
        mov     r1,a
        mov     a,#0x08
        addc    a,b
        mov     r2,a
        mov     dptr,#0x0532
        movx    a,@dptr
        mov     b,#0x12
        mul     ab
        add     a,r1
        mov     r1,a
        mov     a,r2
        addc    a,b
        mov     r2,a
        mov     dptr,#0x0536
        mov     a,#0x01
        movx    @dptr,a
        inc     dptr
        mov     a,r2
        movx    @dptr,a
        inc     dptr
        mov     a,r1
        movx    @dptr,a
        mov     r0,#0x39
        mov     r4,#0x05
        mov     r5,#0x01
        mov     dptr,#0x0533
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     r6,#0x00
        mov     r7,#0x12
        lcall   c51_copy
        mov     dptr,#0x0533
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r0,a
        mov     r4,ar2
        mov     r5,ar3
        inc     dptr
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     r6,#0x00
        mov     r7,#0x12
        lcall   c51_copy
        mov     dptr,#0x0536
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r0,a
        mov     r4,ar2
        mov     r5,ar3
        mov     r3,#0x01
        mov     r2,#0x05
        mov     r1,#0x39
        mov     r6,#0x00
        mov     r7,#0x12
        ljmp    c51_copy

        .org    0x930f
f_930f:
        mov     a,r5
        xrl     a,#0x01
        jnz     l_9353
        mov     dptr,#0xe086
        movx    @dptr,a
        mov     dptr,#0xe087
        movx    @dptr,a
        mov     dptr,#0xe088
        movx    @dptr,a
        mov     dptr,#0xe089
        movx    @dptr,a
        mov     dptr,#0xe08a
        movx    @dptr,a
        mov     dptr,#0xe08b
        movx    @dptr,a
        mov     dptr,#0xe08c
        movx    @dptr,a
        mov     dptr,#0xe08d
        movx    @dptr,a
        mov     dptr,#0xe08e
        movx    @dptr,a
        mov     dptr,#0xe08f
        movx    @dptr,a
        mov     dptr,#0xe090
        movx    @dptr,a
        mov     dptr,#0xe091
        movx    @dptr,a
        mov     dptr,#0xe092
        movx    @dptr,a
        mov     dptr,#0xe093
        movx    @dptr,a
        mov     dptr,#0xe094
        movx    @dptr,a
        ljmp    l_93da
l_9353:
        mov     a,r7
        dec     a
        jz      l_939e
        inc     a
        jz      l_935d
        ljmp    l_93de
l_935d:
        mov     dptr,#0xe644
        movx    a,@dptr
        mov     dptr,#0xe086
        movx    @dptr,a
        mov     dptr,#0xe645
        movx    a,@dptr
        mov     dptr,#0xe087
        movx    @dptr,a
        mov     dptr,#0xe640
        movx    a,@dptr
        mov     dptr,#0xe088
        movx    @dptr,a
        mov     dptr,#0xe641
        movx    a,@dptr
        mov     dptr,#0xe089
        movx    @dptr,a
        mov     dptr,#0xe646
        movx    a,@dptr
        mov     dptr,#0xe08a
        movx    @dptr,a
        mov     dptr,#0xe647
        movx    a,@dptr
        mov     dptr,#0xe08b
        movx    @dptr,a
        mov     dptr,#0xe642
        movx    a,@dptr
        mov     dptr,#0xe08c
        movx    @dptr,a
        mov     dptr,#0xe643
        movx    a,@dptr
        mov     dptr,#0xe08d
        movx    @dptr,a
        ret
l_939e:
        mov     dptr,#0xe694
        movx    a,@dptr
        mov     dptr,#0xe08e
        movx    @dptr,a
        mov     dptr,#0xe695
        movx    a,@dptr
        mov     dptr,#0xe08f
        movx    @dptr,a
        mov     dptr,#0xe690
        movx    a,@dptr
        mov     dptr,#0xe090
        movx    @dptr,a
        mov     dptr,#0xe691
        movx    a,@dptr
        mov     dptr,#0xe091
        movx    @dptr,a
        mov     dptr,#0xe696
        movx    a,@dptr
        mov     dptr,#0xe092
        movx    @dptr,a
        mov     dptr,#0xe697
        movx    a,@dptr
        mov     dptr,#0xe093
        movx    @dptr,a
        mov     dptr,#0xe692
        movx    a,@dptr
        mov     dptr,#0xe094
        movx    @dptr,a
        mov     dptr,#0xe693
        movx    a,@dptr
l_93da:
        mov     dptr,#0xe095
        movx    @dptr,a
l_93de:
        ret

        .org    0x93df
f_93df:
        mov     a,r7
        jz      l_93e5
        ljmp    l_9473
l_93e5:
        mov     r7,a
        lcall   f_cefb
        clr     a
        mov     dptr,#0x04ea
        movx    @dptr,a
l_93ee:
        mov     dptr,#0x04ea
        movx    a,@dptr
        mov     r7,a
        clr     c
        subb    a,#0x02
        jnc     l_942d
        lcall   tx_stop
        mov     dptr,#0x04ea
        movx    a,@dptr
        mov     r7,a
        mov     r5,#0x01
        lcall   f_8b22
        mov     dptr,#0x04ea
        movx    a,@dptr
        mov     r7,a
        add     a,#<tx_state
        mov     dpl,a
        clr     a
        addc    a,#>tx_state
        mov     dph,a
        mov     a,#0x02
        movx    @dptr,a
        clr     a
        mov     r5,a
        lcall   f_d5ec
        mov     dptr,#0x04ea
        movx    a,@dptr
        mov     r7,a
        clr     a
        mov     r5,a
        lcall   f_d60f
        mov     dptr,#0x04ea
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        sjmp    l_93ee
l_942d:
        clr     a
        mov     dptr,#0x04ea
        movx    @dptr,a
l_9432:
        mov     dptr,#0x04ea
        movx    a,@dptr
        mov     r7,a
        clr     c
        subb    a,#0x04
        jnc     l_94aa
        clr     a
        mov     r5,a
        lcall   f_ce97
        mov     dptr,#0x04ea
        movx    a,@dptr
        mov     r7,a
        clr     a
        mov     r5,a
        lcall   rx_set_hpd
        mov     dptr,#0x04ea
        movx    a,@dptr
        mov     r7,a
        mov     r5,#0x01
        lcall   rx_hpd_low
        mov     dptr,#0x04ea
        movx    a,@dptr
        mov     r7,a
        add     a,#<rx_state
        mov     dpl,a
        clr     a
        addc    a,#>rx_state
        mov     dph,a
        mov     a,#0x02
        movx    @dptr,a
        clr     a
        mov     r5,a
        lcall   f_b211
        mov     dptr,#0x04ea
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        sjmp    l_9432
l_9473:
        clr     a
        mov     r7,a
        lcall   rx_switch
        mov     dptr,#0x04df
        movx    a,@dptr
        mov     r7,a
        lcall   f_c1bd
        clr     a
        mov     r7,a
        lcall   f_cefb
        mov     dptr,#board_type
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r7,a
        mov     dptr,#tx_route
        movx    a,@dptr
        add     a,r7
        mov     r7,a
        lcall   f_b901
        mov     dptr,#board_type
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r7,a
        mov     dptr,#tx_route
        movx    a,@dptr
        add     a,r7
        mov     r7,a
        lcall   f_8ddf
        lcall   f_701d
l_94aa:
        lcall   f_c59c
        ret

; I2C側から0xe0b0に書かれた値で入力を切り替える。mainは初期化で1回呼ぶだけなので、切り替えには使われない。
        .org    0x94ae
host_select:
        mov     dptr,#0x04ea
        mov     a,r7
        movx    @dptr,a
        clr     a
        inc     dptr
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        mov     r0,#0xef
        mov     r4,#0x04
        mov     r5,#0x01
        mov     r3,#0xff
        mov     r2,#>t_b9f2
        mov     r1,#<t_b9f2
        mov     r6,a
        mov     r7,#0x20
        lcall   c51_copy
        mov     dptr,#0x04ea
        movx    a,@dptr
        cjne    a,#0x01,l_94f1
        clr     a
        mov     dptr,#0x04ed
        movx    @dptr,a
        mov     dptr,#tick
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0b86
        lcall   c51_lstxdata
        mov     r7,#0x00
        ret
l_94f1:
        mov     r3,#0x01
        mov     r2,#0x0b
        mov     r1,#0x86
        mov     r5,#0x50
        mov     r4,#0x00
        lcall   elapsed
        mov     a,r7
        jz      l_9572
        mov     dptr,#0xe0b0
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0b85
        movx    a,@dptr
        xrl     a,r7
        jz      l_955e
        mov     dptr,#0xe0b0
        movx    a,@dptr
        anl     a,#0x0f
        mov     r6,a
        mov     dptr,#0x04eb
        movx    @dptr,a
        mov     a,r7
        swap    a
        anl     a,#0x0f
        inc     dptr
        movx    @dptr,a
        mov     a,r6
        clr     c
        subb    a,#0x01
        jc      l_953a
        mov     dptr,#0x04eb
        movx    a,@dptr
        mov     r7,a
        setb    c
        subb    a,#0x04
        jnc     l_953a
        mov     a,r7
        dec     a
        mov     dptr,#tx_source
        movx    @dptr,a
        mov     dptr,#0x04ed
        mov     a,#0x01
        movx    @dptr,a
l_953a:
        mov     dptr,#0x04ec
        movx    a,@dptr
        mov     r7,a
        clr     c
        subb    a,#0x01
        jc      l_9556
        mov     a,r7
        setb    c
        subb    a,#0x04
        jnc     l_9556
        mov     a,r7
        dec     a
        mov     dptr,#tx_source+1
        movx    @dptr,a
        mov     dptr,#0x04ed
        mov     a,#0x01
        movx    @dptr,a
l_9556:
        mov     dptr,#0xe0b0
        movx    a,@dptr
        mov     dptr,#0x0b85
        movx    @dptr,a
l_955e:
        mov     dptr,#tick
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0b86
        lcall   c51_lstxdata
l_9572:
        mov     dptr,#0x04ed
        movx    a,@dptr
        mov     r7,a
        ret

        .org    0x9578
f_9578:
        mov     a,r5
        jnz     l_95a7
        mov     a,#0xcf
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#0x04
        mov     dph,a
        movx    a,@dptr
        mov     r6,a
        mov     a,#0xd1
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#0x04
        mov     dph,a
        movx    a,@dptr
        mov     r4,a
        clr     c
        subb    a,r6
        mov     a,#0xd3
        jc      l_959b
        sjmp    l_95cd
l_959b:
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#0x04
        mov     dph,a
        mov     a,r4
        movx    @dptr,a
        sjmp    l_95e5
l_95a7:
        mov     a,r5
        cjne    a,#0x01,l_95bb
        mov     a,#0xd1
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#0x04
        mov     dph,a
        movx    a,@dptr
        mov     r6,a
        mov     a,#0xd3
        sjmp    l_95cd
l_95bb:
        mov     a,r5
        cjne    a,#0x02,l_95d9
        mov     a,#0xcf
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#0x04
        mov     dph,a
        movx    a,@dptr
        mov     r6,a
        mov     a,#0xd3
l_95cd:
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#0x04
        mov     dph,a
        mov     a,r6
        movx    @dptr,a
        sjmp    l_95e5
l_95d9:
        mov     a,#0xd3
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#0x04
        mov     dph,a
        clr     a
        movx    @dptr,a
l_95e5:
        mov     a,r7
        mov     dptr,#0xe085
        jnz     l_9611
        movx    a,@dptr
        anl     a,#0xcc
        mov     r6,a
        movx    @dptr,a
        mov     a,#0xcf
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#0x04
        mov     dph,a
        movx    a,@dptr
        orl     a,r6
        mov     r6,a
        mov     dptr,#0xe085
        movx    @dptr,a
        mov     a,#0xd3
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#0x04
        mov     dph,a
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        sjmp    l_963b
l_9611:
        movx    a,@dptr
        anl     a,#0x33
        mov     r6,a
        movx    @dptr,a
        mov     a,#0xcf
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#0x04
        mov     dph,a
        movx    a,@dptr
        add     a,acc
        add     a,acc
        orl     a,r6
        mov     r6,a
        mov     dptr,#0xe085
        movx    @dptr,a
        mov     a,#0xd3
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#0x04
        mov     dph,a
        movx    a,@dptr
        swap    a
        rlc     a
        rlc     a
        anl     a,#0xc0
l_963b:
        orl     a,r6
        mov     dptr,#0xe085
        movx    @dptr,a
        ret

        .org    0x9641
f_9641:
        mov     dptr,#0x04ee
        mov     a,r7
        movx    @dptr,a
        clr     a
        inc     dptr
        movx    @dptr,a
        mov     a,r5
        cjne    a,#0x01,l_9687
        mov     dptr,#0x04ee
        movx    a,@dptr
        mov     r3,a
        add     a,acc
        add     a,acc
        add     a,#<0x0b6a
        mov     dpl,a
        clr     a
        addc    a,#>0x0b6a
        mov     dph,a
        lcall   c51_lstkxdata
        .db     0x00,0x00,0x00,0x00
        mov     a,#0x72
        add     a,r3
        mov     dpl,a
        clr     a
        addc    a,#0x0b
        mov     dph,a
        clr     a
        movx    @dptr,a
        mov     dptr,#0x04ee
        movx    a,@dptr
        add     a,acc
        add     a,#<0x0b66
        mov     dpl,a
        clr     a
        addc    a,#>0x0b66
        mov     dph,a
        clr     a
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        sjmp    l_9703
l_9687:
        mov     dptr,#0x04ee
        movx    a,@dptr
        mov     b,#0x04
        mul     ab
        add     a,#0x6a
        mov     r1,a
        mov     a,#0x0b
        addc    a,b
        mov     r2,a
        mov     r3,#0x01
        movx    a,@dptr
        add     a,acc
        add     a,#<0x0b66
        mov     dpl,a
        clr     a
        addc    a,#>0x0b66
        mov     dph,a
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        lcall   elapsed
        mov     a,r7
        jnz     l_96b2
        sjmp    l_9703
l_96b2:
        mov     dptr,#tick
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x04ee
        movx    a,@dptr
        mov     r3,a
        add     a,acc
        add     a,acc
        add     a,#<0x0b6a
        mov     dpl,a
        clr     a
        addc    a,#>0x0b6a
        mov     dph,a
        lcall   c51_lstxdata
        mov     a,#0x72
        add     a,r3
        mov     dpl,a
        clr     a
        addc    a,#0x0b
        mov     dph,a
        movx    a,@dptr
        jnz     l_96f1
        mov     a,#0x72
        add     a,r3
        mov     dpl,a
        clr     a
        addc    a,#0x0b
        mov     dph,a
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        sjmp    l_9703
l_96f1:
        mov     dptr,#0x04ef
        mov     a,#0x01
        movx    @dptr,a
        mov     a,#0x72
        add     a,r3
        mov     dpl,a
        clr     a
        addc    a,#0x0b
        mov     dph,a
        clr     a
        movx    @dptr,a
l_9703:
        mov     dptr,#0x04ef
        movx    a,@dptr
        mov     r7,a
        ret

        .org    0x9709
f_9709:
        mov     dptr,#0x0504
        mov     a,r7
        movx    @dptr,a
        inc     dptr
        mov     a,r5
        movx    @dptr,a
        mov     r6,#0x01
        mov     r7,#0x80
        push    ar6
        push    ar7
        mov     r7,#0xff
        push    ar7
        mov     r7,a
        dec     r6
        mov     r4,#0x01
        mov     r5,#0x80
        lcall   c51_imul
        mov     a,#0x01
        add     a,r7
        mov     r1,a
        mov     a,#0x00
        addc    a,r6
        mov     r2,a
        mov     r3,#0x01
        pop     ar5
        pop     ar7
        pop     ar6
        lcall   c51_memset
        mov     dptr,#0x0504
        movx    a,@dptr
        mov     r7,a
        jz      l_974d
        xrl     a,#0x01
        jz      l_974d
        mov     a,r7
        xrl     a,#0x04
        jz      l_974d
        mov     a,r7
        cjne    a,#0x05,l_9772
l_974d:
        mov     dptr,#0x0505
        movx    a,@dptr
        mov     r7,a
        lcall   f_dd0b
        mov     dptr,#0x0505
        movx    a,@dptr
        mov     r7,a
        mov     r6,#0x00
        mov     r4,#0x01
        mov     r5,#0x80
        lcall   c51_imul
        mov     a,#0x01
        add     a,r7
        mov     r1,a
        mov     a,#0x00
        addc    a,r6
        mov     r2,a
        mov     r3,#0x01
        movx    a,@dptr
        mov     r7,a
        ljmp    l_8024
l_9772:
        mov     dptr,#0x0504
        movx    a,@dptr
        cjne    a,#0x02,l_979e
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     r6,#0x00
        mov     r4,#0x01
        mov     r5,#0x80
        lcall   c51_imul
        mov     a,#0x01
        add     a,r7
        mov     r1,a
        mov     a,#0x00
        addc    a,r6
        mov     r0,ar1
        mov     r4,a
        mov     r5,#0x01
        mov     r3,#0xff
        mov     r2,#>t_e082
        mov     r1,#<t_e082
        mov     r6,#0x01
        mov     r7,#0x80
        ljmp    c51_copy
l_979e:
        mov     dptr,#0x0504
        movx    a,@dptr
        cjne    a,#0x03,l_97cf
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     r6,#0x00
        mov     r4,#0x01
        mov     r5,#0x80
        lcall   c51_imul
        mov     a,#0x01
        add     a,r7
        mov     r1,a
        mov     a,#0x00
        addc    a,r6
        mov     r2,a
        mov     r3,#0x01
        mov     dptr,#0x050d
        mov     a,#0x01
        movx    @dptr,a
        inc     dptr
        mov     a,#0x80
        movx    @dptr,a
        mov     r7,#0x00
        mov     r6,#0x11
        mov     r5,#0x01
        dec     r4
        lcall   f_8c0d
l_97cf:
        ret

        .org    0x97d0
f_97d0:
        mov     dptr,#0x04ea
        mov     a,r7
        movx    @dptr,a
        clr     a
        inc     dptr
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
l_97dc:
        mov     dptr,#0x04ed
        movx    a,@dptr
        mov     r7,a
        clr     c
        subb    a,#0x04
        jc      l_97e9
        ljmp    l_9869
l_97e9:
        lcall   rx_has_5v
        mov     a,r7
        jz      l_9807
        mov     dptr,#0x04eb
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x04ed
        movx    a,@dptr
        mov     r6,a
        mov     a,#0x01
        mov     r0,ar6
        inc     r0
        sjmp    l_9802
l_9800:
        clr     c
        rlc     a
l_9802:
        djnz    r0,l_9800
        orl     a,r7
        sjmp    l_981e
l_9807:
        mov     dptr,#0x04eb
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x04ed
        movx    a,@dptr
        mov     r6,a
        mov     a,#0x01
        mov     r0,ar6
        inc     r0
        sjmp    l_981a
l_9818:
        clr     c
        rlc     a
l_981a:
        djnz    r0,l_9818
        cpl     a
        anl     a,r7
l_981e:
        mov     dptr,#0x04eb
        movx    @dptr,a
        mov     dptr,#0x04ed
        movx    a,@dptr
        mov     r7,a
        add     a,#<rx_state
        mov     dpl,a
        clr     a
        addc    a,#>rx_state
        mov     dph,a
        movx    a,@dptr
        cjne    a,#0x03,l_9847
        mov     dptr,#0x04ec
        movx    a,@dptr
        mov     r6,a
        mov     a,#0x01
        mov     r0,ar7
        inc     r0
        sjmp    l_9842
l_9840:
        clr     c
        rlc     a
l_9842:
        djnz    r0,l_9840
        orl     a,r6
        sjmp    l_985c
l_9847:
        mov     dptr,#0x04ec
        movx    a,@dptr
        mov     r7,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        mov     a,#0x01
        mov     r0,ar6
        inc     r0
        sjmp    l_9858
l_9856:
        clr     c
        rlc     a
l_9858:
        djnz    r0,l_9856
        cpl     a
        anl     a,r7
l_985c:
        mov     dptr,#0x04ec
        movx    @dptr,a
        mov     dptr,#0x04ed
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        ljmp    l_97dc
l_9869:
        mov     dptr,#0x04eb
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0afd
        movx    a,@dptr
        cjne    a,ar7,l_9888
        mov     dptr,#0x04ec
        movx    a,@dptr
        mov     r6,a
        mov     dptr,#0x0afe
        movx    a,@dptr
        cjne    a,ar6,l_9888
        mov     dptr,#0x04ea
        movx    a,@dptr
        cjne    a,#0x01,l_9895
l_9888:
        mov     dptr,#0xe081
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0x04ec
        movx    a,@dptr
        mov     dptr,#0xe083
        movx    @dptr,a
l_9895:
        ret

        .org    0x9896
f_9896:
        movx    a,@dptr
        mov     b,#0x2e
        mul     ab
        add     a,#<0x085a
        mov     dpl,a
        clr     a
        addc    a,#>0x085a
        mov     dph,a
        mov     a,dpl
        add     a,r6
        mov     dpl,a
        clr     a
        addc    a,dph
        mov     dph,a
        movx    a,@dptr
        mov     r5,a

        .org    0x98b0
f_98b0:
        mov     dptr,#0x0519
        mov     a,r5
        movx    @dptr,a
        mov     dptr,#0x0518
        mov     a,r7
        movx    @dptr,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        mov     a,r7
        mov     b,#0x80
        mul     ab
        add     a,#<0x074a
        mov     dpl,a
        clr     a
        addc    a,#>0x074a
        mov     dph,a
        mov     a,dpl
        add     a,r6
        mov     dpl,a
        clr     a
        addc    a,dph
        mov     dph,a
        movx    a,@dptr
        mov     r7,a
        clr     a
        mov     r4,a
        mov     r5,a
        mov     r6,a
        mov     r0,#0x08
        lcall   f_0e3c
        mov     r0,ar4
        mov     r1,ar5
        mov     r2,ar6
        mov     r3,ar7
        mov     dptr,#0x0519
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0518
        movx    a,@dptr
        mov     b,#0x80
        mul     ab
        add     a,#<0x074b
        mov     dpl,a
        clr     a
        addc    a,#>0x074b
        mov     dph,a
        mov     a,dpl
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,dph
        mov     dph,a
        movx    a,@dptr
        mov     r7,a
        clr     a
        mov     r4,a
        mov     r5,a
        mov     r6,a
        mov     a,r3
        add     a,r7
        mov     r7,a
        mov     a,r6
        addc    a,r2
        mov     r6,a
        mov     a,r5
        addc    a,r1
        mov     r5,a
        mov     a,r4
        addc    a,r0
        mov     r4,a
        mov     r0,#0x08
        lcall   f_0e3c
        mov     r0,ar4
        mov     r1,ar5
        mov     r2,ar6
        mov     r3,ar7
        mov     dptr,#0x0519
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0518
        movx    a,@dptr
        mov     b,#0x80
        mul     ab
        add     a,#<0x074c
        mov     dpl,a
        clr     a
        addc    a,#>0x074c
        mov     dph,a
        mov     a,dpl
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,dph
        mov     dph,a
        movx    a,@dptr
        mov     r7,a
        clr     a
        mov     r4,a
        mov     r5,a
        mov     r6,a
        mov     a,r3
        add     a,r7
        mov     r7,a
        mov     a,r6
        addc    a,r2
        mov     r6,a
        mov     a,r5
        addc    a,r1
        mov     r5,a
        mov     a,r4
        addc    a,r0
        mov     r4,a
        ret

; 開始時刻(ポインターr3:r2:r1)からr4:r5だけ経ったかを返す。単位は250us。
        .org    0x995a
elapsed:
        mov     dptr,#0x0519
        mov     a,r4
        movx    @dptr,a
        inc     dptr
        mov     a,r5
        movx    @dptr,a
        mov     dptr,#0x0516
        mov     a,r3
        movx    @dptr,a
        inc     dptr
        mov     a,r2
        movx    @dptr,a
        inc     dptr
        mov     a,r1
        movx    @dptr,a
        mov     dptr,#tick
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x051f
        lcall   c51_lstxdata
        lcall   f_0e4f
        mov     dptr,#0x051b
        lcall   c51_lstxdata
        mov     dptr,#0x051f
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x051b
        movx    a,@dptr
        mov     r0,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r3,a
        setb    c
        lcall   f_0e18
        jc      l_99dc
        mov     dptr,#0x051f
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0516
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        lcall   f_0e6f
        mov     dptr,#0x051f
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x051b
        lcall   c51_lstxdata
l_99dc:
        mov     dptr,#0x0519
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        clr     a
        mov     r4,a
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r0,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        add     a,r7
        mov     r7,a
        mov     a,r2
        addc    a,r6
        mov     r6,a
        mov     a,r5
        addc    a,r1
        mov     r5,a
        mov     a,r4
        addc    a,r0
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r0,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r3,a
        setb    c
        lcall   f_0e18
        mov     r7,#0x00
        jc      l_9a13
        mov     r7,#0x01
l_9a13:
        ret

        .org    0x9a14
f_9a14:
        mov     dptr,#0x0522
        lcall   c51_lstxdata
        mov     dptr,#0x0522
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     r0,#0x10
        lcall   f_0e29
        mov     dptr,#0x052a
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0x0522
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     r0,#0x08
        lcall   f_0e29
        mov     dptr,#0x052b
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0x0522
        inc     dptr
        inc     dptr
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0xe108
        mov     a,#0xbf
        movx    @dptr,a
        mov     a,#0xff
        movx    @dptr,a
        mov     dptr,#0xe056
        mov     a,#0x06
        movx    @dptr,a
        mov     dptr,#0xe055
        mov     a,#0x04
        movx    @dptr,a
        clr     a
        movx    @dptr,a
        mov     dptr,#0x0529
        movx    a,@dptr
        dec     a
        orl     a,#0xc0
        mov     dptr,#0xe05e
        movx    @dptr,a
        mov     dptr,#0xe05a
        mov     a,#0x20
        movx    @dptr,a
        clr     a
        movx    @dptr,a
        mov     dptr,#0xe058
        mov     a,#0x21
        movx    @dptr,a
        clr     a
        mov     r6,a
l_9a84:
        mov     dptr,#0x0529
        movx    a,@dptr
        mov     r5,a
        mov     a,r6
        clr     c
        subb    a,r5
        jnc     l_9a9f
        lcall   c51_cldptr
        mov     dptr,#0xe059
        movx    @dptr,a
        mov     a,#0x01
        add     a,r1
        mov     r1,a
        clr     a
        addc    a,r2
        mov     r2,a
        inc     r6
        sjmp    l_9a84
l_9a9f:
        mov     dptr,#0x052a
        movx    a,@dptr
        mov     dptr,#0xe05b
        movx    @dptr,a
        mov     dptr,#0x052b
        movx    a,@dptr
        mov     dptr,#0xe05c
        movx    @dptr,a
        mov     dptr,#0xe05d
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0xe05e
        mov     a,#0xc0
        movx    @dptr,a
        mov     dptr,#0xe056
        mov     a,#0x02
        movx    @dptr,a
        mov     dptr,#0xe055
        mov     a,#0x0c
        movx    @dptr,a
        clr     a
        movx    @dptr,a
        ret

        .org    0x9ac9
f_9ac9:
        mov     a,r1
        add     a,#0x80
        mov     r1,a
        clr     a
        addc    a,r2
        mov     r2,a
        mov     dptr,#0x071a
        mov     a,r3
        movx    @dptr,a
        inc     dptr
        mov     a,r2
        movx    @dptr,a
        inc     dptr
        mov     a,r1
        movx    @dptr,a
        lcall   c51_cldptr
        cjne    a,#0x02,l_9af6
        mov     dptr,#0x071a
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x0001
        lcall   c51_cldoptr
        xrl     a,#0x03
        jz      l_9af9
l_9af6:
        mov     r7,#0x00
        ret
l_9af9:
        clr     a
        mov     dptr,#0x071d
        movx    @dptr,a
l_9afe:
        mov     dptr,#0x071d
        movx    a,@dptr
        mov     r7,a
        clr     c
        subb    a,#0x80
        jnc     l_9b7a
        mov     dptr,#0x071a
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dpl,r7
        mov     dph,#0x00
        lcall   c51_cldoptr
        anl     a,#0xe0
        xrl     a,#0xe0
        jnz     l_9b72
        mov     dptr,#0x071d
        movx    a,@dptr
        mov     r7,a
        mov     r6,#0x00
        mov     dpl,a
        mov     dph,r6
        inc     dptr
        lcall   c51_cldoptr
        xrl     a,#0x78
        jnz     l_9b72
        mov     a,r7
        add     a,#0x02
        mov     r7,a
        mov     a,r6
        rlc     a
        mov     r6,a
        mov     dptr,#0x071a
        inc     dptr
        inc     dptr
        mov     dpl,r7
        mov     dph,r6
        lcall   c51_cldoptr
        mov     dptr,#0x0721
        movx    @dptr,a
        mov     r3,#0xff
        mov     r2,#>s_51b8
        mov     r1,#<s_51b8             ; "extension count=%bx"
        lcall   printf
        mov     dptr,#0x071d
        movx    a,@dptr
        add     a,#0x02
        mov     r7,a
        clr     a
        rlc     a
        mov     r6,a
        mov     dptr,#0x071a
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dpl,r7
        mov     dph,r6
        lcall   c51_cldoptr
        mov     r7,a
        ret
l_9b72:
        mov     dptr,#0x071d
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        sjmp    l_9afe
l_9b7a:
        mov     r7,#0x01
        ret

        .org    0x9b7d
f_9b7d:
        mov     dptr,#0x04ee
        mov     a,r7
        movx    @dptr,a
        clr     a
        inc     dptr
        movx    @dptr,a
        mov     dptr,#0x04ee
        movx    a,@dptr
        add     a,#<tx_source
        mov     dpl,a
        clr     a
        addc    a,#>tx_source
        mov     dph,a
        movx    a,@dptr
        mov     r7,a
        clr     a
        mov     r5,a
        lcall   f_bd96
        mov     dptr,#0x04ef
        mov     a,r7
        movx    @dptr,a
        setb    c
        subb    a,#0x00
        jnc     l_9ba6
        ljmp    l_9c2e
l_9ba6:
        movx    a,@dptr
        xrl     a,#0x01
        jnz     l_9bd0
        mov     dptr,#tx_source+1
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#tx_source
        movx    a,@dptr
        cjne    a,ar7,l_9bc0
        clr     a
        mov     r7,a
        lcall   tx_stop
        mov     r7,#0x01
        sjmp    l_9bc5
l_9bc0:
        mov     dptr,#0x04ee
        movx    a,@dptr
        mov     r7,a
l_9bc5:
        lcall   tx_stop
        mov     r3,#0xff
        mov     r2,#>s_2818
        mov     r1,#<s_2818             ; "RX%bx avmute set"
        sjmp    l_9c19
l_9bd0:
        mov     dptr,#0x04ef
        movx    a,@dptr
        xrl     a,#0x02
        jnz     l_9c2e
        mov     dptr,#tx_source+1
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#tx_source
        movx    a,@dptr
        cjne    a,ar7,l_9bfd
        mov     r5,#0x01
        clr     a
        mov     r7,a
        lcall   tx_start
        mov     dptr,#tx_state
        mov     a,#0x03
        movx    @dptr,a
        mov     r5,#0x01
        mov     r7,#0x01
        lcall   tx_start
        mov     dptr,#tx_state+1
        sjmp    l_9c10
l_9bfd:
        mov     dptr,#0x04ee
        lcall   f_1dd9
        mov     dptr,#0x04ee
        movx    a,@dptr
        add     a,#<tx_state
        mov     dpl,a
        clr     a
        addc    a,#>tx_state
        mov     dph,a
l_9c10:
        mov     a,#0x03
        movx    @dptr,a
        mov     r3,#0xff
        mov     r2,#>s_282b
        mov     r1,#<s_282b             ; "RX%bx avmute clr"
l_9c19:
        mov     dptr,#0x04ee
        movx    a,@dptr
        add     a,#<tx_source
        mov     dpl,a
        clr     a
        addc    a,#>tx_source
        mov     dph,a
        movx    a,@dptr
        mov     dptr,#0x0721
        movx    @dptr,a
        lcall   printf
l_9c2e:
        ret

        .org    0x9c2f
f_9c2f:
        clr     a
        mov     r7,a
        mov     r6,a
l_9c32:
        mov     a,#0x4d
        add     a,r6
        mov     dpl,a
        clr     a
        addc    a,#0x09
        mov     dph,a
        movx    a,@dptr
        mov     r5,a
        mov     a,#0xcd
        add     a,r6
        mov     dpl,a
        clr     a
        addc    a,#0x08
        mov     dph,a
        movx    a,@dptr
        xrl     a,r5
        jz      l_9c66
        mov     a,r7
        mov     b,#0x80
        mul     ab
        add     a,#<0x08cd
        mov     dpl,a
        clr     a
        addc    a,#>0x08cd
        mov     dph,a
        mov     a,dpl
        add     a,r6
        mov     dpl,a
        clr     a
        addc    a,dph
        mov     dph,a
        clr     a
        movx    @dptr,a
l_9c66:
        inc     r6
        mov     a,r6
        cjne    a,#0x03,l_9c32
        clr     a
        mov     r6,a
l_9c6d:
        mov     a,r6
        add     a,acc
        add     a,#<0x0950
        mov     dpl,a
        clr     a
        addc    a,#>0x0950
        mov     dph,a
        movx    a,@dptr
        mov     r5,a
        mov     a,r6
        add     a,acc
        add     a,#<0x08d0
        mov     dpl,a
        clr     a
        addc    a,#>0x08d0
        mov     dph,a
        movx    a,@dptr
        cjne    a,ar5,l_9ca9
        mov     a,r6
        add     a,acc
        add     a,#<0x0951
        mov     dpl,a
        clr     a
        addc    a,#>0x0951
        mov     dph,a
        movx    a,@dptr
        mov     r5,a
        mov     a,r6
        add     a,acc
        add     a,#<0x08d1
        mov     dpl,a
        clr     a
        addc    a,#>0x08d1
        mov     dph,a
        movx    a,@dptr
        xrl     a,r5
        jz      l_9cd9
l_9ca9:
        mov     a,r7
        mov     b,#0x80
        mul     ab
        add     a,#<0x08d0
        mov     dpl,a
        clr     a
        addc    a,#>0x08d0
        mov     dph,a
        mov     b,#0x02
        mov     a,r6
        lcall   c51_offxadd
        mov     a,#0x01
        movx    @dptr,a
        mov     a,r7
        mov     b,#0x80
        mul     ab
        add     a,#<0x08d1
        mov     dpl,a
        clr     a
        addc    a,#>0x08d1
        mov     dph,a
        mov     b,#0x02
        mov     a,r6
        lcall   c51_offxadd
        mov     a,#0x01
        movx    @dptr,a
l_9cd9:
        inc     r6
        mov     a,r6
        cjne    a,#0x08,l_9c6d
        ret

        .org    0x9cdf
f_9cdf:
        mov     dptr,#0x0511
        mov     a,r7
        movx    @dptr,a
        clr     a
        mov     dptr,#0x0513
        movx    @dptr,a
        lcall   f_a480
        clr     a
        mov     dptr,#0x0512
        movx    @dptr,a
l_9cf1:
        mov     dptr,#0x0511
        movx    a,@dptr
        mov     r7,a
        mov     b,#0x2e
        mul     ab
        add     a,#<0x084a
        mov     dpl,a
        clr     a
        addc    a,#>0x084a
        mov     dph,a
        movx    a,@dptr
        mov     r6,a
        mov     dptr,#0x0512
        movx    a,@dptr
        mov     r5,a
        clr     c
        subb    a,r6
        jnc     l_9d87
        mov     a,r7
        mov     b,#0x2e
        mul     ab
        add     a,#<0x084b
        mov     dpl,a
        clr     a
        addc    a,#>0x084b
        mov     dph,a
        mov     a,dpl
        add     a,r5
        mov     dpl,a
        clr     a
        addc    a,dph
        mov     dph,a
        movx    a,@dptr
        xrl     a,#0x03
        jnz     l_9d7e
        mov     dptr,#0x0512
        movx    a,@dptr
        mov     r6,a
        mov     dptr,#0x0511
        movx    a,@dptr
        mov     b,#0x2e
        mul     ab
        add     a,#<0x0869
        mov     dpl,a
        clr     a
        addc    a,#>0x0869
        mov     dph,a
        mov     a,dpl
        add     a,r6
        mov     dpl,a
        clr     a
        addc    a,dph
        mov     dph,a
        movx    a,@dptr
        clr     c
        subb    a,#0x05
        jc      l_9d7e
        mov     dptr,#0x0511
        lcall   f_9896
        mov     dptr,#0x0514
        lcall   c51_lstxdata
        mov     r7,#0xc4
        mov     r6,#0x5d
        mov     r5,#0xd8
        mov     r4,#0x00
        mov     dptr,#0x0514
        movx    a,@dptr
        mov     r0,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r3,a
        clr     c
        lcall   f_0e18
        jnz     l_9d7e
        mov     dptr,#0x0513
        inc     a
        movx    @dptr,a
l_9d7e:
        mov     dptr,#0x0512
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        ljmp    l_9cf1
l_9d87:
        mov     dptr,#0x0513
        movx    a,@dptr
        mov     r7,a
        ret

        .org    0x9d8d
f_9d8d:
        mov     a,r7
        dec     a
        jz      l_9dc5
        dec     a
        jz      l_9dec
        dec     a
        jz      l_9e13
        add     a,#0x03
        jz      l_9d9e
        ljmp    l_9e39
l_9d9e:
        mov     dptr,#0xf0a0
        mov     a,#0x01
        movx    @dptr,a
        mov     dptr,#0xf0a1
        movx    @dptr,a
        clr     a
        mov     dptr,#0xf0a0
        movx    @dptr,a
        mov     dptr,#0xf0a1
        movx    @dptr,a
        mov     a,r5
        mov     dptr,#0xe534
        cjne    a,#0x01,l_9dc0
        movx    a,@dptr
        orl     a,#0x01
        movx    @dptr,a
        anl     a,#0xfe
        movx    @dptr,a
        ret
l_9dc0:
        movx    a,@dptr
        orl     a,#0x01
        movx    @dptr,a
        ret
l_9dc5:
        mov     dptr,#0xf0a4
        mov     a,#0x01
        movx    @dptr,a
        mov     dptr,#0xf0a5
        movx    @dptr,a
        clr     a
        mov     dptr,#0xf0a4
        movx    @dptr,a
        mov     dptr,#0xf0a5
        movx    @dptr,a
        mov     a,r5
        mov     dptr,#0xe534
        cjne    a,#0x01,l_9de7
        movx    a,@dptr
        orl     a,#0x02
        movx    @dptr,a
        anl     a,#0xfd
        movx    @dptr,a
        ret
l_9de7:
        movx    a,@dptr
        orl     a,#0x02
        movx    @dptr,a
        ret
l_9dec:
        mov     dptr,#0xf0a8
        mov     a,#0x01
        movx    @dptr,a
        mov     dptr,#0xf0a9
        movx    @dptr,a
        clr     a
        mov     dptr,#0xf0a8
        movx    @dptr,a
        mov     dptr,#0xf0a9
        movx    @dptr,a
        mov     a,r5
        mov     dptr,#0xe534
        cjne    a,#0x01,l_9e0e
        movx    a,@dptr
        orl     a,#0x04
        movx    @dptr,a
        anl     a,#0xfb
        movx    @dptr,a
        ret
l_9e0e:
        movx    a,@dptr
        orl     a,#0x04
        movx    @dptr,a
        ret
l_9e13:
        mov     dptr,#0xf0ac
        mov     a,#0x01
        movx    @dptr,a
        mov     dptr,#0xf0ad
        movx    @dptr,a
        clr     a
        mov     dptr,#0xf0ac
        movx    @dptr,a
        mov     dptr,#0xf0ad
        movx    @dptr,a
        mov     a,r5
        mov     dptr,#0xe534
        cjne    a,#0x01,l_9e35
        movx    a,@dptr
        orl     a,#0x08
        movx    @dptr,a
        anl     a,#0xf7
        movx    @dptr,a
        ret
l_9e35:
        movx    a,@dptr
        orl     a,#0x08
        movx    @dptr,a
l_9e39:
        ret

        .org    0x9e3a
f_9e3a:
        mov     dptr,#0x0512
        lcall   c51_lstxdata
        mov     dptr,#0x0512
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     r0,#0x10
        lcall   f_0e29
        mov     dptr,#0x051a
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0x0512
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     r0,#0x08
        lcall   f_0e29
        mov     dptr,#0x051b
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0x0512
        inc     dptr
        inc     dptr
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0xe108
        mov     a,#0xbf
        movx    @dptr,a
        mov     a,#0xff
        movx    @dptr,a
        mov     dptr,#0x0519
        movx    a,@dptr
        dec     a
        orl     a,#0x40
        mov     dptr,#0xe05e
        movx    @dptr,a
        mov     dptr,#0xe05a
        mov     a,#0x20
        movx    @dptr,a
        clr     a
        movx    @dptr,a
        mov     dptr,#0x051a
        movx    a,@dptr
        mov     dptr,#0xe05b
        movx    @dptr,a
        mov     dptr,#0x051b
        movx    a,@dptr
        mov     dptr,#0xe05c
        movx    @dptr,a
        mov     dptr,#0xe05d
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0xe056
        mov     a,#0x03
        movx    @dptr,a
        mov     dptr,#0xe055
        mov     a,#0x0c
        movx    @dptr,a
        clr     a
        movx    @dptr,a
        mov     dptr,#0xe058
        mov     a,#0x21
        movx    @dptr,a
        mov     r7,#0x0a
        mov     r6,#0x00
        lcall   f_dd72
        clr     a
        mov     r7,a
l_9ec6:
        mov     dptr,#0x0519
        movx    a,@dptr
        mov     r6,a
        mov     a,r7
        clr     c
        subb    a,r6
        jnc     l_9ee1
        mov     dptr,#0xe05f
        movx    a,@dptr
        lcall   f_0ce3
        mov     a,#0x01
        add     a,r1
        mov     r1,a
        clr     a
        addc    a,r2
        mov     r2,a
        inc     r7
        sjmp    l_9ec6
l_9ee1:
        ret

        .org    0x9ee2
f_9ee2:
        mov     r3,#0x01
        mov     r5,#0x02
        clr     a
        mov     r7,a

        .org    0x9ee8
f_9ee8:
        mov     dptr,#0x055d
        mov     a,r5
        movx    @dptr,a
        inc     dptr
        mov     a,r3
        movx    @dptr,a
        inc     dptr
        mov     a,r2
        movx    @dptr,a
        inc     dptr
        mov     a,r1
        movx    @dptr,a
        clr     a
        mov     r6,a
l_9ef8:
        mov     a,r7
        mov     b,#0x2e
        mul     ab
        add     a,#<0x084a
        mov     dpl,a
        clr     a
        addc    a,#>0x084a
        mov     dph,a
        movx    a,@dptr
        mov     r5,a
        mov     a,r6
        clr     c
        subb    a,r5
        jnc     l_9f86
        mov     a,r7
        mov     b,#0x2e
        mul     ab
        add     a,#<0x084b
        mov     dpl,a
        clr     a
        addc    a,#>0x084b
        mov     dph,a
        mov     a,dpl
        add     a,r6
        mov     dpl,a
        clr     a
        addc    a,dph
        mov     dph,a
        movx    a,@dptr
        mov     r5,a
        mov     dptr,#0x055d
        movx    a,@dptr
        mov     r4,a
        mov     a,r5
        xrl     a,r4
        jnz     l_9f82
        mov     a,r7
        mov     b,#0x2e
        mul     ab
        add     a,#<0x085a
        mov     dpl,a
        clr     a
        addc    a,#>0x085a
        mov     dph,a
        mov     a,dpl
        add     a,r6
        mov     dpl,a
        clr     a
        addc    a,dph
        mov     dph,a
        movx    a,@dptr
        mov     r5,a
        mov     dptr,#0x055e
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     a,r5
        lcall   f_0ce3
        mov     a,r7
        mov     b,#0x2e
        mul     ab
        add     a,#<0x0869
        mov     dpl,a
        clr     a
        addc    a,#>0x0869
        mov     dph,a
        mov     a,dpl
        add     a,r6
        mov     dpl,a
        clr     a
        addc    a,dph
        mov     dph,a
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0561
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     a,r7
        ljmp    f_0ce3
l_9f82:
        inc     r6
        ljmp    l_9ef8
l_9f86:
        ret

; PCからの5Vの有無で状態を変える。5Vが来たら0→1、消えたら2へ。
        .org    0x9f87
rx_check_5v:
        mov     dptr,#0x04ed
        mov     a,r3
        movx    @dptr,a
        inc     dptr
        mov     a,r2
        movx    @dptr,a
        inc     dptr
        mov     a,r1
        movx    @dptr,a
        mov     dptr,#0x04ec
        mov     a,r7
        movx    @dptr,a
        lcall   rx_has_5v               ; 5Vがあるか
        mov     a,r7
        xrl     a,#0x01
        jnz     l_9ffd
        mov     dptr,#0x04ed
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x04ec
        movx    a,@dptr
        mov     dpl,a
        mov     dph,#0x00
        lcall   c51_cldoptr
        mov     r6,a
        xrl     a,#0x02
        jz      l_a02a
        mov     a,r6
        xrl     a,#0x01
        jz      l_a02a
        mov     a,r6
        jnz     l_9fd5
        mov     a,r7
        xrl     a,#0x01
        jnz     l_a02a
        mov     dptr,#0x04ec
        movx    a,@dptr
        mov     dpl,a
        mov     dph,#0x00
        mov     a,#0x01
        sjmp    l_a027
l_9fd5:
        mov     dptr,#0x04ed
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x04ec
        movx    a,@dptr
        mov     r6,a
        mov     dpl,a
        mov     dph,#0x00
        lcall   c51_cldoptr
        xrl     a,#0x03
        jnz     l_a02a
        mov     a,r7
        jnz     l_a02a
        mov     dpl,r6
        mov     dph,#0x00
        mov     a,#0x02
        sjmp    l_a027
l_9ffd:
        mov     dptr,#0x04ed
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dptr,#0x04ec
        movx    a,@dptr
        mov     dpl,a
        mov     dph,#0x00
        lcall   c51_cldoptr
        mov     r7,a
        xrl     a,#0x02
        jz      l_a02a
        mov     a,r7
        jz      l_a02a
        mov     dptr,#0x04ec
        movx    a,@dptr
        mov     dpl,a
        mov     dph,#0x00
        mov     a,#0x02
l_a027:
        lcall   c51_cstoptr
l_a02a:
        ret

        .org    0xa02b
f_a02b:
        clr     c
        rrc     a
        add     a,#<0x0506
        mov     dpl,a
        clr     a
        addc    a,#>0x0506
        mov     dph,a
        movx    a,@dptr
        mov     r5,a
        lcall   f_754b

        .org    0xa03b
f_a03b:
        mov     dptr,#0x0501
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0512
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#board_type
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r6,a
        mov     dptr,#tx_route
        movx    a,@dptr
        add     a,r6
        mov     dptr,#t_e642
        movc    a,@a+dptr
        xrl     a,r7
        jnz     l_a087
        mov     dptr,#0xe784
        movx    a,@dptr
        orl     a,#0x40
        movx    @dptr,a
        mov     dptr,#0xe173
        movx    a,@dptr
        anl     a,#0xfb
        movx    @dptr,a
        orl     a,#0x04
        movx    @dptr,a
        mov     r7,#0x64
        mov     r6,#0x00
        lcall   delay_us
        mov     dptr,#0xe784
        movx    a,@dptr
        anl     a,#0xbf
        movx    @dptr,a
        mov     r7,#0x32
        mov     r6,#0x00
        lcall   delay_us
        mov     dptr,#0x0512
        movx    a,@dptr
        mov     r7,a
        lcall   f_8fa3
l_a087:
        mov     dptr,#board_type
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r7,a
        mov     dptr,#tx_route
        movx    a,@dptr
        add     a,r7
        mov     dptr,#t_e662
        movc    a,@a+dptr
        mov     r7,a
        mov     dptr,#0x0512
        movx    a,@dptr
        xrl     a,r7
        jnz     l_a0ce
        mov     dptr,#0xe794
        movx    a,@dptr
        orl     a,#0x40
        movx    @dptr,a
        mov     dptr,#0xe173
        movx    a,@dptr
        anl     a,#0xf7
        movx    @dptr,a
        orl     a,#0x08
        movx    @dptr,a
        mov     r7,#0x64
        mov     r6,#0x00
        lcall   delay_us
        mov     dptr,#0xe794
        movx    a,@dptr
        anl     a,#0xbf
        movx    @dptr,a
        mov     r7,#0x32
        mov     r6,#0x00
        lcall   delay_us
        mov     dptr,#0x0512
        movx    a,@dptr
        mov     r7,a
        lcall   f_8fa3
l_a0ce:
        ret

        .org    0xa0cf
s_a0cf:
        .db     0x0d,0x0a
        .ascii  "RX0 rterm cali=%bx"
        .db     0x00
s_a0e4:
        .db     0x0d,0x0a
        .ascii  "RX1 rterm cali=%bx"
        .db     0x00
s_a0f9:
        .db     0x0d,0x0a
        .ascii  "RX2 rterm cali=%bx"
        .db     0x00
s_a10e:
        .db     0x0d,0x0a
        .ascii  "RX3 rterm cali=%bx"
        .db     0x00
s_a123:
        .db     0x0a
        .ascii  "anacdr rxpll0 cal start!"
        .db     0x0a
        .db     0x00
s_a13e:
        .db     0x0a
        .ascii  "anacdr rxpll1 cal start!"
        .db     0x0a
        .db     0x00
s_a159:
        .db     0x0d,0x0a
        .ascii  "EdidBlock=%bx"
        .db     0x00
t_a169:
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00

        .org    0xa171
f_a171:
        mov     dptr,#0x0517
        mov     a,r7
        movx    @dptr,a
        inc     dptr
        mov     a,r3
        movx    @dptr,a
        inc     dptr
        mov     a,r2
        movx    @dptr,a
        inc     dptr
        mov     a,r1
        movx    @dptr,a
        inc     dptr
        mov     a,#0x03
        movx    @dptr,a
        clr     a
        mov     r7,a
l_a185:
        mov     dptr,#0x0878
        movx    a,@dptr
        mov     r6,a
        mov     a,r7
        clr     c
        subb    a,r6
        jc      l_a192
        ljmp    l_a20f
l_a192:
        mov     a,#0x79
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#0x08
        mov     dph,a
        movx    a,@dptr
        xrl     a,#0x01
        jnz     l_a20b
        mov     a,#0x97
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#0x08
        mov     dph,a
        movx    a,@dptr
        mov     r6,a
        mov     dptr,#0x051b
        movx    a,@dptr
        mov     r5,a
        mov     a,r6
        mov     b,r5
        div     ab
        inc     dptr
        movx    @dptr,a
        clr     a
        mov     r6,a
l_a1ba:
        mov     dptr,#0x051c
        movx    a,@dptr
        mov     r5,a
        mov     a,r6
        clr     c
        subb    a,r5
        jnc     l_a20b
        mov     dptr,#0x051b
        movx    a,@dptr
        mov     r5,a
        mov     a,r6
        mov     b,r5
        mul     ab
        mov     r5,a
        mov     a,#0x88
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#0x08
        mov     dph,a
        movx    a,@dptr
        add     a,r5
        add     a,#<0x07ca
        mov     dpl,a
        clr     a
        addc    a,#>0x07ca
        mov     dph,a
        movx    a,@dptr
        mov     r4,a
        anl     a,#0x78
        rrc     a
        rrc     a
        rrc     a
        anl     a,#0x1f
        mov     r3,a
        mov     dptr,#0x0517
        movx    a,@dptr
        cjne    a,ar3,l_a208
        mov     a,r4
        anl     a,#0x07
        mov     r7,a
        inc     dptr
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     a,r7
        lcall   f_0ce3
        mov     r7,#0x01
        ret
l_a208:
        inc     r6
        sjmp    l_a1ba
l_a20b:
        inc     r7
        ljmp    l_a185
l_a20f:
        mov     r7,#0x00
        ret

        .org    0xa212
f_a212:
        mov     r4,ar7
        mov     a,r4
        clr     c
        subb    a,#0x03
        jnc     l_a22c
        mov     a,r4
        clr     c
        rrc     a
        add     a,#0x81
        mov     r7,a
        clr     a
        addc    a,#0xe3
        mov     r2,a
        mov     r3,ar7
        mov     a,r4
        jb      acc.0,l_a25d
        sjmp    l_a24e
l_a22c:
        mov     a,r4
        setb    c
        subb    a,#0x02
        jc      l_a267
        mov     a,r4
        subb    a,#0x14
        jnc     l_a267
        mov     a,r4
        add     a,#0x01
        mov     r7,a
        clr     a
        rlc     a
        clr     c
        rrc     a
        mov     a,r7
        rrc     a
        add     a,#0x81
        mov     r7,a
        clr     a
        addc    a,#0xe3
        mov     r2,a
        mov     r3,ar7
        mov     a,r4
        jnb     acc.0,l_a25d
l_a24e:
        mov     dpl,r3
        mov     dph,r2
        movx    a,@dptr
        anl     a,#0x0f
        movx    @dptr,a
        mov     a,r5
        swap    a
        anl     a,#0xf0
        mov     r5,a
        sjmp    l_a296
l_a25d:
        mov     dpl,r3
        mov     dph,r2
        movx    a,@dptr
        anl     a,#0xf0
        movx    @dptr,a
        sjmp    l_a296
l_a267:
        mov     a,r4
        cjne    a,#0x14,l_a279
        mov     a,r5
        swap    a
        anl     a,#0xf0
        mov     r5,a
        mov     dptr,#0xe38d
        movx    a,@dptr
        anl     a,#0x0f
        movx    @dptr,a
        sjmp    l_a296
l_a279:
        mov     a,r4
        cjne    a,#0x15,l_a286
        mov     dptr,#0xe38d
        movx    a,@dptr
        anl     a,#0xf0
        movx    @dptr,a
        sjmp    l_a296
l_a286:
        mov     a,r4
        cjne    a,#0x16,l_a29a
        mov     a,r5
        swap    a
        anl     a,#0xf0
        mov     r5,a
        mov     dptr,#0xe38e
        movx    a,@dptr
        anl     a,#0x0f
        movx    @dptr,a
l_a296:
        movx    a,@dptr
        orl     a,r5
        movx    @dptr,a
        ret
l_a29a:
        mov     a,r4
        cjne    a,#0x2b,l_a2ae
        mov     a,r5
        swap    a
        anl     a,#0xf0
        mov     r5,a
        mov     dptr,#0xe380
        movx    a,@dptr
        anl     a,#0x0f
        movx    @dptr,a
        mov     r6,ar5
        orl     a,r6
        movx    @dptr,a
l_a2ae:
        ret

        .org    0xa2af
f_a2af:
        mov     a,r5
        setb    c
        subb    a,#0x00
        jc      l_a2bb
        mov     r6,#0x07
        mov     r4,#0x05
        sjmp    l_a2be
l_a2bb:
        clr     a
        mov     r6,a
        mov     r4,a
l_a2be:
        mov     r3,#0x07
        mov     r2,#0x07
        mov     a,r7
        dec     a
        jz      l_a2ed
        dec     a
        jz      l_a30a
        dec     a
        jz      l_a327
        add     a,#0x03
        jnz     l_a349
        mov     a,r6
        add     a,#0x30
        mov     dptr,#0xe211
        movx    @dptr,a
        mov     a,r4
        swap    a
        anl     a,#0xf0
        add     a,r3
        mov     dptr,#0xe212
        movx    @dptr,a
        mov     a,r2
        swap    a
        anl     a,#0xf0
        mov     dptr,#0xe213
        movx    @dptr,a
        mov     dptr,#0xe214
        sjmp    l_a346
l_a2ed:
        mov     a,r6
        add     a,#0x30
        mov     dptr,#0xe219
        movx    @dptr,a
        mov     a,r4
        swap    a
        anl     a,#0xf0
        add     a,r3
        mov     dptr,#0xe21a
        movx    @dptr,a
        mov     a,r2
        swap    a
        anl     a,#0xf0
        mov     dptr,#0xe21b
        movx    @dptr,a
        mov     dptr,#0xe21c
        sjmp    l_a346
l_a30a:
        mov     a,r6
        add     a,#0x30
        mov     dptr,#0xe221
        movx    @dptr,a
        mov     a,r4
        swap    a
        anl     a,#0xf0
        add     a,r3
        mov     dptr,#0xe222
        movx    @dptr,a
        mov     a,r2
        swap    a
        anl     a,#0xf0
        mov     dptr,#0xe223
        movx    @dptr,a
        mov     dptr,#0xe224
        sjmp    l_a346
l_a327:
        mov     a,r6
        add     a,#0x30
        mov     dptr,#0xe229
        movx    @dptr,a
        mov     r7,ar4
        mov     a,r7
        swap    a
        anl     a,#0xf0
        add     a,r3
        mov     dptr,#0xe22a
        movx    @dptr,a
        mov     r7,ar2
        mov     a,r7
        swap    a
        anl     a,#0xf0
        mov     dptr,#0xe22b
        movx    @dptr,a
        mov     dptr,#0xe22c
l_a346:
        mov     a,#0x20
        movx    @dptr,a
l_a349:
        ret

        .org    0xa34a
f_a34a:
        mov     dptr,#0x04ff
        mov     a,r7
        movx    @dptr,a
        inc     dptr
        mov     a,#0x02
        movx    @dptr,a
        movx    a,@dptr
        mov     r7,a
        mov     r6,#0x00
        mov     r4,#0x01
        mov     r5,#0x80
        lcall   c51_imul
        mov     a,#0x01
        add     a,r7
        mov     r1,a
        mov     a,#0x00
        addc    a,r6
        mov     r2,a
        mov     r3,#0x01
        clr     a
        mov     dptr,#0x0511
        movx    @dptr,a
        mov     r5,a
        lcall   f_b4dc
        mov     dptr,#0x0500
        movx    a,@dptr
        mov     r7,a
        mov     r6,#0x00
        mov     r4,#0x01
        mov     r5,#0x80
        lcall   c51_imul
        mov     a,#0x81
        add     a,r7
        mov     r1,a
        mov     a,#0x00
        addc    a,r6
        mov     r2,a
        mov     r3,#0x01
        mov     dptr,#0x0511
        mov     a,#0x01
        movx    @dptr,a
        clr     a
        mov     r5,a
        lcall   f_b4dc
        mov     dptr,#0x0500
        movx    a,@dptr
        mov     r7,a
        mov     r6,#0x00
        mov     r4,#0x01
        mov     r5,#0x80
        lcall   c51_imul
        mov     a,#0x01
        add     a,r7
        mov     r1,a
        mov     a,#0x01
        addc    a,r6
        mov     r2,a
        mov     r3,#0x01
        mov     dptr,#0x0511
        mov     a,#0x02
        movx    @dptr,a
        clr     a
        mov     r5,a
        lcall   f_b4dc
        mov     dptr,#0x04ff
        movx    a,@dptr
        mov     r7,a
        lcall   f_c5e0
        mov     dptr,#0x0500
        movx    a,@dptr
        mov     r7,a
        mov     r6,#0x00
        mov     r4,#0x01
        mov     r5,#0x80
        lcall   c51_imul
        mov     a,#0x01
        add     a,r7
        mov     r1,a
        mov     a,#0x00
        addc    a,r6
        mov     r2,a
        mov     r3,#0x01
        clr     a
        mov     r7,a
        lcall   f_c334
        mov     dptr,#0x0500
        movx    a,@dptr
        mov     r7,a
        ret

        .org    0xa3e2
f_a3e2:
        mov     dptr,#0xe203
        movx    a,@dptr
        anl     a,#0x7f
        movx    @dptr,a
        anl     a,#0xbf
        movx    @dptr,a
        mov     dptr,#0xf0b5
        movx    a,@dptr
        orl     a,#0x08
        movx    @dptr,a
        mov     dptr,#0xf00b
        movx    a,@dptr
        orl     a,#0x20
        movx    @dptr,a
        anl     a,#0xef
        movx    @dptr,a
        mov     dptr,#0xe38b
        movx    a,@dptr
        anl     a,#0xf0
        orl     a,#0x0b
        movx    @dptr,a
        mov     dptr,#0xe38d
        mov     a,#0x77
        movx    @dptr,a
        mov     dptr,#0xe38e
        movx    @dptr,a
        mov     dptr,#0xe589
        mov     a,#0x01
        movx    @dptr,a
        mov     dptr,#0xe58a
        movx    a,@dptr
        orl     a,#0x20
        movx    @dptr,a
        mov     r5,a
        mov     dptr,#0xf00a
        movx    a,@dptr
        orl     a,#0x07
        movx    @dptr,a
        mov     a,r5
        orl     a,#0x05
        mov     dptr,#0xe58a
        movx    @dptr,a
        mov     dptr,#0xe577
        movx    a,@dptr
        anl     a,#0xf0
        movx    @dptr,a
        mov     dptr,#0xe578
        movx    a,@dptr
        mov     r6,a
        anl     a,#0x0f
        orl     a,#0x10
        mov     r7,a
        mov     a,r6
        orl     a,r7
        movx    @dptr,a
        mov     dptr,#0xe383
        mov     a,#0x77
        movx    @dptr,a
        clr     a
        mov     dptr,#0xe587
        movx    @dptr,a
        mov     dptr,#0xe588
        mov     a,#0x04
        movx    @dptr,a
        mov     dptr,#0xf026
        mov     a,#0x10
        movx    @dptr,a
        mov     dptr,#0xe204
        mov     a,#0x20
        movx    @dptr,a
        mov     dptr,#0xf02f
        mov     a,#0xff
        movx    @dptr,a
        mov     dptr,#0xf030
        movx    @dptr,a
        mov     dptr,#0xf01b
        mov     a,#0x1c
        movx    @dptr,a
        clr     a
        mov     dptr,#0xe3b7
        movx    @dptr,a
        mov     dptr,#0xf022
        mov     a,#0xff
        movx    @dptr,a
        ret

        .org    0xa479
f_a479:
        mov     a,r7
        movx    @dptr,a
        inc     dptr
        mov     a,r5
        movx    @dptr,a
        clr     a
        mov     r7,a

        .org    0xa480
f_a480:
        mov     r2,ar7
        mov     a,r2
        mov     b,#0x2e
        mul     ab
        add     a,#<0x084a
        mov     dpl,a
        clr     a
        addc    a,#>0x084a
        mov     dph,a
        clr     a
        movx    @dptr,a
        mov     r7,a
l_a493:
        mov     a,r2
        mov     b,#0x2e
        mul     ab
        add     a,#<0x084b
        mov     dpl,a
        clr     a
        addc    a,#>0x084b
        mov     dph,a
        mov     a,dpl
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,dph
        mov     dph,a
        clr     a
        movx    @dptr,a
        mov     a,r2
        mov     b,#0x2e
        mul     ab
        add     a,#<0x085a
        mov     dpl,a
        clr     a
        addc    a,#>0x085a
        mov     dph,a
        mov     a,dpl
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,dph
        mov     dph,a
        clr     a
        movx    @dptr,a
        mov     a,r2
        mov     b,#0x2e
        mul     ab
        add     a,#<0x0869
        mov     dpl,a
        clr     a
        addc    a,#>0x0869
        mov     dph,a
        mov     a,dpl
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,dph
        mov     dph,a
        clr     a
        movx    @dptr,a
        inc     r7
        mov     a,r7
        cjne    a,#0x0f,l_a493
        mov     r7,ar2
        mov     r5,#0x01
        lcall   f_856a
        mov     r5,#0x02
        lcall   f_856a
        mov     r5,#0x03
        lcall   f_856a
        mov     r5,#0x04
        lcall   f_856a
        mov     r5,#0x05
        lcall   f_856a
        mov     r5,#0x06
        lcall   f_856a
        mov     r5,#0x07
        ljmp    f_856a

        .org    0xa50b
f_a50b:
        clr     a
        mov     dptr,#0x04ea
        movx    @dptr,a
        mov     a,r7
        cjne    a,#0x01,l_a52d
        clr     a
        movx    @dptr,a
        mov     dptr,#tick
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0b9e
        lcall   c51_lstxdata
        mov     r7,#0x00
        ret
l_a52d:
        mov     r3,#0x01
        mov     r2,#0x0b
        mov     r1,#0x9e
        mov     r5,#0x50
        mov     r4,#0x00
        lcall   elapsed
        mov     a,r7
        jz      l_a597
        mov     dptr,#0xe0b4
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0b9d
        movx    a,@dptr
        xrl     a,r7
        jz      l_a583
        mov     a,r7
        jnb     acc.0,l_a554
        clr     a
        mov     dptr,#0x04e3
        movx    @dptr,a
        sjmp    l_a55a
l_a554:
        mov     dptr,#0x04e3
        mov     a,#0x01
        movx    @dptr,a
l_a55a:
        mov     a,r7
        jnb     acc.1,l_a565
        clr     a
        mov     dptr,#0x04e2
        movx    @dptr,a
        sjmp    l_a56b
l_a565:
        mov     dptr,#0x04e2
        mov     a,#0x01
        movx    @dptr,a
l_a56b:
        mov     dptr,#0x04e2
        movx    a,@dptr
        mov     r7,a
        lcall   f_c6a7
        mov     dptr,#0x04e3
        movx    a,@dptr
        mov     r7,a
        lcall   f_ddfd
        mov     dptr,#0xe0b4
        movx    a,@dptr
        mov     dptr,#0x0b9d
        movx    @dptr,a
l_a583:
        mov     dptr,#tick
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0b9e
        lcall   c51_lstxdata
l_a597:
        mov     dptr,#0x04ea
        movx    a,@dptr
        mov     r7,a
        ret

        .org    0xa59d
printf_verbose:
        mov     dptr,#0x0521
        mov     a,r3
        movx    @dptr,a
        inc     dptr
        mov     a,r2
        movx    @dptr,a
        inc     dptr
        mov     a,r1
        movx    @dptr,a
        mov     dptr,#0x0000
        movx    a,@dptr
        setb    c
        subb    a,#0x00
        jc      l_a62e
        mov     dptr,#0x054c
        mov     a,#0x01
        movx    @dptr,a
        inc     dptr
        mov     a,#0x05
        movx    @dptr,a
        inc     dptr
        mov     a,#0x24
        movx    @dptr,a
        mov     dptr,#0x0521
        movx    a,@dptr
        mov     r1,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     dptr,#0x056e
        xch     a,r1
        movx    @dptr,a
        inc     dptr
        mov     a,r2
        movx    @dptr,a
        inc     dptr
        mov     a,r1
        movx    @dptr,a
        mov     dptr,#0x054c
        movx    a,@dptr
        mov     r1,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     dptr,#0x0571
        xch     a,r1
        movx    @dptr,a
        inc     dptr
        mov     a,r2
        movx    @dptr,a
        inc     dptr
        mov     a,r1
        movx    @dptr,a
        mov     r3,#0x01
        mov     r2,#0x05
        mov     r1,#0x50
        lcall   f_c29b
        clr     a
        mov     dptr,#0x054f
        movx    @dptr,a
l_a5f7:
        mov     r3,#0x01
        mov     r2,#0x05
        mov     r1,#0x50
        lcall   f_dd22
        mov     dptr,#0x054f
        movx    a,@dptr
        mov     r5,a
        mov     r3,a
        rlc     a
        subb    a,acc
        mov     r2,a
        clr     c
        mov     a,r3
        subb    a,r7
        mov     a,r2
        subb    a,r6
        jnc     l_a62e
        mov     a,r5
        mov     r7,a
        rlc     a
        subb    a,acc
        mov     r6,a
        mov     a,#0x50
        add     a,r7
        mov     dpl,a
        mov     a,#0x05
        addc    a,r6
        mov     dph,a
        movx    a,@dptr
        mov     r7,a
        lcall   putchar
        mov     dptr,#0x054f
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        sjmp    l_a5f7
l_a62e:
        ret

        .org    0xa62f
f_a62f:
        mov     dptr,#0x0550
        mov     a,r3
        movx    @dptr,a
        inc     dptr
        mov     a,r2
        movx    @dptr,a
        inc     dptr
        mov     a,r1
        movx    @dptr,a
        clr     a
        mov     dptr,#0x0559
        movx    @dptr,a
        mov     r5,a
l_a640:
        clr     a
        mov     r4,a
l_a642:
        mov     dptr,#0x0553
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dpl,r4
        mov     dph,#0x00
        lcall   c51_cldoptr
        mov     r7,a
        mov     dptr,#0x0550
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dpl,r5
        mov     dph,#0x00
        lcall   c51_cldoptr
        cjne    a,ar7,l_a687
        jz      l_a687
        mov     dptr,#0x0559
        movx    a,@dptr
        mov     r7,a
        mov     a,r5
        anl     a,#0x07
        mov     r6,a
        mov     a,#0x01
        mov     r0,ar6
        inc     r0
        sjmp    l_a680
l_a67e:
        clr     c
        rlc     a
l_a680:
        djnz    r0,l_a67e
        orl     a,r7
        mov     dptr,#0x0559
        movx    @dptr,a
l_a687:
        inc     r4
        mov     a,r4
        cjne    a,#0x20,l_a642
        mov     a,r5
        anl     a,#0x07
        mov     r7,a
        cjne    r7,#0x07,l_a6b8
        mov     dptr,#0x0559
        movx    a,@dptr
        mov     r7,a
        mov     a,r5
        rrc     a
        rrc     a
        rrc     a
        anl     a,#0x1f
        mov     r6,a
        mov     dptr,#0x0556
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dpl,r6
        mov     dph,#0x00
        mov     a,r7
        lcall   c51_cstoptr
        clr     a
        mov     dptr,#0x0559
        movx    @dptr,a
l_a6b8:
        inc     r5
        mov     a,r5
        xrl     a,#0x20
        jnz     l_a640
        ret

        .org    0xa6bf
f_a6bf:
        mov     dptr,#0x0500
        mov     a,r7
        movx    @dptr,a
        jnz     l_a705
        mov     dptr,#0xe173
        movx    a,@dptr
        anl     a,#0xfe
        movx    @dptr,a
        orl     a,#0x01
        movx    @dptr,a
        mov     dptr,#0xe25a
        movx    a,@dptr
        orl     a,#0x80
        movx    @dptr,a
        orl     a,#0x40
        movx    @dptr,a
        anl     a,#0xf7
        movx    @dptr,a
        mov     dptr,#0xe250
        movx    a,@dptr
        orl     a,#0x80
        movx    @dptr,a
        mov     dptr,#0xe784
        movx    a,@dptr
        orl     a,#0x80
        movx    @dptr,a
        mov     dptr,#0xe780
        movx    a,@dptr
        anl     a,#0x7f
        movx    @dptr,a
        orl     a,#0x80
        movx    @dptr,a
        mov     r3,#0xff
        mov     r2,#>s_a123
        mov     r1,#<s_a123             ; "anacdr rxpll0 cal start!"
        lcall   printf
        mov     r7,#0x0a
        mov     r6,#0x00
        lcall   delay_ms
l_a705:
        mov     dptr,#0x0500
        movx    a,@dptr
        xrl     a,#0x01
        jnz     l_a74c
        mov     dptr,#0xe173
        movx    a,@dptr
        anl     a,#0xfd
        movx    @dptr,a
        orl     a,#0x02
        movx    @dptr,a
        mov     dptr,#0xe27a
        movx    a,@dptr
        orl     a,#0x80
        movx    @dptr,a
        orl     a,#0x40
        movx    @dptr,a
        anl     a,#0xf7
        movx    @dptr,a
        mov     dptr,#0xe270
        movx    a,@dptr
        orl     a,#0x80
        movx    @dptr,a
        mov     dptr,#0xe794
        movx    a,@dptr
        orl     a,#0x80
        movx    @dptr,a
        mov     dptr,#0xe790
        movx    a,@dptr
        anl     a,#0x7f
        movx    @dptr,a
        orl     a,#0x80
        movx    @dptr,a
        mov     r3,#0xff
        mov     r2,#>s_a13e
        mov     r1,#<s_a13e             ; "anacdr rxpll1 cal start!"
        lcall   printf
        mov     r7,#0x0a
        mov     r6,#0x00
        lcall   delay_ms
l_a74c:
        ret
l_a74d:
        mov     dptr,#0x0550
        mov     a,r7
        movx    @dptr,a
        inc     dptr
        mov     a,r3
        movx    @dptr,a
        inc     dptr
        mov     a,r2
        movx    @dptr,a
        inc     dptr
        mov     a,r1
        movx    @dptr,a
        clr     a
        inc     dptr
        movx    @dptr,a
l_a75e:
        mov     dptr,#0x084a
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0554
        movx    a,@dptr
        mov     r6,a
        clr     c
        subb    a,r7
        jnc     l_a7d9
        mov     a,#0x4b
        add     a,r6
        mov     dpl,a
        clr     a
        addc    a,#0x08
        mov     dph,a
        movx    a,@dptr
        xrl     a,#0x07
        jnz     l_a7d1
        mov     dptr,#0x0554
        movx    a,@dptr
        mov     r7,a
        add     a,#<0x085a
        mov     dpl,a
        clr     a
        addc    a,#>0x085a
        mov     dph,a
        movx    a,@dptr
        mov     r6,a
        add     a,#<0x074a
        mov     dpl,a
        clr     a
        addc    a,#>0x074a
        mov     dph,a
        movx    a,@dptr
        mov     r5,a
        mov     dptr,#0x0550
        movx    a,@dptr
        mov     r4,a
        mov     a,r5
        cjne    a,ar4,l_a7d1
        mov     a,#0x69
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#0x08
        mov     dph,a
        movx    a,@dptr
        add     a,#0xff
        mov     r5,a
        clr     a
        addc    a,#0xff
        mov     r4,a
        push    ar4
        mov     r7,ar5
        mov     a,#0x4b
        add     a,r6
        mov     r1,a
        clr     a
        addc    a,#0x07
        mov     r0,ar1
        mov     r4,a
        mov     r5,#0x01
        mov     dptr,#0x0551
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        pop     ar6
        lcall   c51_copy
l_a7d1:
        mov     dptr,#0x0554
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        sjmp    l_a75e
l_a7d9:
        ret

        .org    0xa7da
f_a7da:
        mov     a,r7
        dec     a
        jz      l_a81f
        inc     a
        jz      l_a7e4
        ljmp    l_a866
l_a7e4:
        mov     a,r5
        setb    c
        subb    a,#0x00
        jc      l_a819
        mov     a,r3
        jz      l_a7f1
        xrl     a,#0x01
        jnz     l_a805
l_a7f1:
        mov     a,r5
        cjne    a,#0x01,l_a7fa
        mov     dptr,#0xe302
        sjmp    l_a833
l_a7fa:
        mov     a,r5
        mov     dptr,#0xe302
        cjne    a,#0x02,l_a803
        sjmp    l_a858
l_a803:
        sjmp    l_a841
l_a805:
        mov     a,r5
        cjne    a,#0x01,l_a80e
        mov     dptr,#0xe302
        sjmp    l_a84c
l_a80e:
        mov     a,r5
        mov     dptr,#0xe302
        cjne    a,#0x02,l_a817
        sjmp    l_a858
l_a817:
        sjmp    l_a85d
l_a819:
        clr     a
        mov     dptr,#0xe302
        movx    @dptr,a
        ret
l_a81f:
        mov     a,r5
        setb    c
        subb    a,#0x00
        jc      l_a861
        mov     a,r3
        jz      l_a82c
        xrl     a,#0x01
        jnz     l_a845
l_a82c:
        mov     a,r5
        cjne    a,#0x01,l_a838
        mov     dptr,#0xe312
l_a833:
        movx    a,@dptr
        orl     a,#0x2a
        movx    @dptr,a
        ret
l_a838:
        mov     a,r5
        mov     dptr,#0xe312
        cjne    a,#0x02,l_a841
        sjmp    l_a858
l_a841:
        mov     a,#0xaa
        movx    @dptr,a
        ret
l_a845:
        mov     a,r5
        cjne    a,#0x01,l_a851
        mov     dptr,#0xe312
l_a84c:
        movx    a,@dptr
        orl     a,#0x3f
        movx    @dptr,a
        ret
l_a851:
        mov     a,r5
        mov     dptr,#0xe312
        cjne    a,#0x02,l_a85d
l_a858:
        movx    a,@dptr
        orl     a,#0x80
        movx    @dptr,a
        ret
l_a85d:
        mov     a,#0xbf
        movx    @dptr,a
        ret
l_a861:
        clr     a
        mov     dptr,#0xe312
        movx    @dptr,a
l_a866:
        ret
startup:
        mov     r0,#0x7f
        clr     a
l_a86a:
        mov     @r0,a
        djnz    r0,l_a86a
        mov     sp,#0x21
        ljmp    l_a8ae
l_a873:
        ljmp    main
l_a876:
        clr     a
        movc    a,@a+dptr
        inc     dptr
        mov     r0,a
l_a87a:
        clr     a
        movc    a,@a+dptr
        inc     dptr
        jc      l_a882
        mov     @r0,a
        sjmp    l_a883
l_a882:
        movx    @r0,a
l_a883:
        inc     r0
        djnz    r7,l_a87a
        sjmp    l_a8b1
l_a888:
        clr     a
        movc    a,@a+dptr
        inc     dptr
        mov     r0,a
        anl     a,#0x07
        add     a,#0x0c
        xch     a,r0
        clr     c
        rlc     a
        swap    a
        anl     a,#0x0f
        orl     a,#0x20
        xch     a,r0
        movc    a,@a+pc
        jc      l_a8a0
        cpl     a
        anl     a,@r0
        sjmp    l_a8a1
l_a8a0:
        orl     a,@r0
l_a8a1:
        mov     @r0,a
        djnz    r7,l_a888
        sjmp    l_a8b1

        .org    0xa8a6
t_a8a6:
        .db     0x01,0x02,0x04,0x08,0x10,0x20,0x40,0x80
l_a8ae:
        mov     dptr,#t_41d8
l_a8b1:
        clr     a
        mov     r6,#0x01
        movc    a,@a+dptr
        jz      l_a873
        inc     dptr
        mov     r7,a
        anl     a,#0x3f
        jnb     acc.5,l_a8c7
        anl     a,#0x1f
        mov     r6,a
        clr     a
        movc    a,@a+dptr
        inc     dptr
        jz      l_a8c7
        inc     r6
l_a8c7:
        xch     a,r7
        anl     a,#0xc0
        add     a,acc
        jz      l_a876
        jc      l_a888
        clr     a
        movc    a,@a+dptr
        inc     dptr
        mov     r2,a
        clr     a
        movc    a,@a+dptr
        inc     dptr
        mov     r0,a
l_a8d8:
        clr     a
        movc    a,@a+dptr
        inc     dptr
        xch     a,r0
        xch     a,dpl
        xch     a,r0
        xch     a,r2
        xch     a,dph
        xch     a,r2
        movx    @dptr,a
        inc     dptr
        xch     a,r0
        xch     a,dpl
        xch     a,r0
        xch     a,r2
        xch     a,dph
        xch     a,r2
        djnz    r7,l_a8d8
        djnz    r6,l_a8d8
        sjmp    l_a8b1

        .org    0xa8f3
f_a8f3:
        clr     a
        mov     dptr,#0x04ea
        movx    @dptr,a
        mov     a,r7
        cjne    a,#0x01,l_a915
        clr     a
        movx    @dptr,a
        mov     dptr,#tick
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0b99
        lcall   c51_lstxdata
        mov     r7,#0x00
        ret
l_a915:
        mov     r3,#0x01
        mov     r2,#0x0b
        mov     r1,#0x99
        mov     r5,#0x50
        mov     r4,#0x00
        lcall   elapsed
        mov     a,r7
        jz      l_a977
        mov     dptr,#0xe0b2
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0b98
        movx    a,@dptr
        xrl     a,r7
        jz      l_a963
        mov     a,r7
        jnz     l_a93f
        mov     dptr,#0x04e1
        movx    @dptr,a
        mov     dptr,#0x04ea
        inc     a
        movx    @dptr,a
        sjmp    l_a95e
l_a93f:
        mov     a,r7
        cjne    a,#0x01,l_a94f
        mov     dptr,#0x04e1
        mov     a,#0x01
        movx    @dptr,a
        mov     dptr,#0x04ea
        movx    @dptr,a
        sjmp    l_a95e
l_a94f:
        mov     a,r7
        cjne    a,#0x02,l_a95e
        mov     dptr,#0x04e1
        mov     a,#0x02
        movx    @dptr,a
        mov     dptr,#0x04ea
        dec     a
        movx    @dptr,a
l_a95e:
        mov     dptr,#0x04e1
        mov     a,r7
        movx    @dptr,a
l_a963:
        mov     dptr,#tick
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0b99
        lcall   c51_lstxdata
l_a977:
        mov     dptr,#0x04ea
        movx    a,@dptr
        mov     r7,a
        ret

        .org    0xa97d
cec_task:
        mov     dptr,#0x04ea
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0x0af7
        movx    a,@dptr
        jnz     l_a995
        inc     dptr
        movx    a,@dptr
        jnz     l_a995
        mov     r3,a
        mov     r5,a
        mov     r7,a
        lcall   edid_build
        lcall   f_cc2b
l_a995:
        mov     dptr,#0x04ea
        movx    a,@dptr
        xrl     a,#0x01
        jnz     l_a9d0
        mov     r7,#0x14
        mov     r6,a
        lcall   delay_ms
        mov     dptr,#0x0ab8
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r7,a
        inc     dptr
        movx    a,@dptr
        orl     a,r7
        mov     r7,a
        mov     r3,#0xff
        mov     r2,#>t_47df
        mov     r1,#<t_47df
        mov     a,#0x02
        lcall   f_8677
        mov     r7,#0x14
        mov     r6,#0x00
        lcall   delay_ms
        lcall   f_8663
        mov     r7,#0x01
        lcall   f_da04
        mov     r7,#0xc8
        mov     r6,#0x00
        ljmp    delay_ms
l_a9d0:
        mov     r7,#0x0a
        mov     r6,#0x00
        lcall   delay_ms
        mov     dptr,#0x0ab8
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r7,a
        inc     dptr
        movx    a,@dptr
        orl     a,r7
        mov     r7,a
        mov     r3,#0xff
        mov     r2,#>s_47e1
        mov     r1,#<s_47e1             ; "r"
        mov     dptr,#0x04f3
        mov     a,#0x02
        movx    @dptr,a
        lcall   cec_send
        mov     r7,#0x0a
        mov     r6,#0x00
        lcall   delay_ms
        mov     r2,#0x47
        mov     r1,#0xcb
        lcall   f_8667
        clr     a
        mov     r7,a
        lcall   f_da04
        ret

        .org    0xaa06
f_aa06:
        clr     a
        mov     r6,a
        mov     dptr,#0x0500
        mov     a,#0xff
        movx    @dptr,a
        mov     dptr,#board_type
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r1,a
        mov     dptr,#tx_route
        movx    a,@dptr
        add     a,r1
        mov     r5,a
        mov     dptr,#t_e602
        movc    a,@a+dptr
        cjne    a,ar7,l_aa28
        clr     a
        mov     dptr,#0x0500
        movx    @dptr,a
l_aa28:
        mov     a,r5
        mov     dptr,#t_e622
        movc    a,@a+dptr
        cjne    a,ar7,l_aa36
        mov     dptr,#0x0500
        mov     a,#0x01
        movx    @dptr,a
l_aa36:
        mov     dptr,#0x0500
        movx    a,@dptr
        mov     r7,a
        cpl     a
        jz      l_aa8b
        lcall   f_d4a3
        mov     r6,ar7
        mov     dptr,#0x0500
        movx    a,@dptr
        add     a,#<0x0afb
        mov     dpl,a
        clr     a
        addc    a,#>0x0afb
        mov     dph,a
        movx    a,@dptr
        mov     r7,a
        setb    c
        subb    a,r6
        jc      l_aa5a
        mov     a,r7
        subb    a,r6
        sjmp    l_aa6c
l_aa5a:
        mov     dptr,#0x0500
        movx    a,@dptr
        add     a,#<0x0afb
        mov     dpl,a
        clr     a
        addc    a,#>0x0afb
        mov     dph,a
        movx    a,@dptr
        mov     r7,a
        clr     c
        mov     a,r6
        subb    a,r7
l_aa6c:
        mov     dptr,#0x04ff
        movx    @dptr,a
        mov     dptr,#0x0500
        movx    a,@dptr
        add     a,#<0x0afb
        mov     dpl,a
        clr     a
        addc    a,#>0x0afb
        mov     dph,a
        mov     a,r6
        movx    @dptr,a
        mov     dptr,#0x04ff
        movx    a,@dptr
        setb    c
        subb    a,#0x01
        jc      l_aa8b
        mov     r7,#0x01
        ret
l_aa8b:
        mov     r7,#0x00
        ret

        .org    0xaa8e
f_aa8e:
        mov     dptr,#0x0516
        lcall   c51_lstxdata
        mov     dptr,#0x0516
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     r0,#0x10
        lcall   f_0e29
        mov     r3,ar7
        mov     dptr,#0x0516
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     r0,#0x08
        lcall   f_0e29
        mov     r2,ar7
        mov     dptr,#0x0516
        inc     dptr
        inc     dptr
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0xe05e
        mov     a,#0xc0
        movx    @dptr,a
        clr     a
        mov     dptr,#0xe058
        movx    @dptr,a
        mov     dptr,#0xe059
        mov     a,#0x51
        movx    @dptr,a
        mov     dptr,#0xe05a
        mov     a,#0x10
        movx    @dptr,a
        clr     a
        movx    @dptr,a
        mov     dptr,#0x051a
        movx    a,@dptr
        cjne    a,#0x01,l_ab15
        mov     dptr,#0xe056
        mov     a,#0x06
        movx    @dptr,a
        mov     dptr,#0xe055
        mov     a,#0x04
        movx    @dptr,a
        clr     a
        movx    @dptr,a
        mov     dptr,#0xe056
        mov     a,#0x20
        movx    @dptr,a
        mov     r6,ar3
        mov     dptr,#0xe05b
        mov     a,r6
        movx    @dptr,a
        mov     r6,ar2
        mov     dptr,#0xe05c
        mov     a,r6
        movx    @dptr,a
        mov     dptr,#0xe05d
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0xe055
        mov     a,#0x07
        movx    @dptr,a
        clr     a
        movx    @dptr,a
l_ab15:
        ret

        .org    0xab16
f_ab16:
        mov     dptr,#0x0529
        mov     a,r7
        movx    @dptr,a
        clr     a
        inc     dptr
        movx    @dptr,a
l_ab1e:
        mov     dptr,#0x052a
        movx    a,@dptr
        mov     r5,a
        clr     c
        subb    a,#0x03
        jnc     l_ab9c
        mov     dptr,#0x0529
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x053b
        mov     a,#0x01
        movx    @dptr,a
        inc     dptr
        mov     a,#0x05
        movx    @dptr,a
        inc     dptr
        mov     a,#0x2d
        movx    @dptr,a
        mov     r3,#0x01
        mov     r2,#0x05
        mov     r1,#0x2c
        lcall   f_8468
        mov     dptr,#0x052a
        movx    a,@dptr
        inc     a
        inc     dptr
        movx    @dptr,a
l_ab4b:
        mov     dptr,#0x052b
        movx    a,@dptr
        mov     r5,a
        setb    c
        subb    a,#0x03
        jnc     l_ab94
        mov     dptr,#0x0529
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x053b
        mov     a,#0x01
        movx    @dptr,a
        inc     dptr
        mov     a,#0x05
        movx    @dptr,a
        inc     dptr
        mov     a,#0x2f
        movx    @dptr,a
        mov     r3,#0x01
        mov     r2,#0x05
        mov     r1,#0x2e
        lcall   f_8468
        mov     dptr,#0x052f
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x052d
        movx    a,@dptr
        setb    c
        subb    a,r7
        jc      l_ab8c
        mov     dptr,#0x0529
        movx    a,@dptr
        mov     r7,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r3,a
        lcall   f_9235
l_ab8c:
        mov     dptr,#0x052b
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        sjmp    l_ab4b
l_ab94:
        mov     dptr,#0x052a
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        sjmp    l_ab1e
l_ab9c:
        ret

        .org    0xab9d
f_ab9d:
        clr     a
        mov     dptr,#0x04ea
        movx    @dptr,a
        mov     dptr,#0x0bb6
        movx    a,@dptr
        clr     c
        subb    a,#0x04
        jc      l_ac1d
        mov     r3,#0xff
        mov     r2,#>s_d8c9
        mov     r1,#<s_d8c9             ; "%.2bx %.2bx %.2bx %.2bx"
        mov     dptr,#0x0bb1
        movx    a,@dptr
        mov     dptr,#0x0524
        movx    @dptr,a
        mov     dptr,#0x0bb2
        movx    a,@dptr
        mov     dptr,#0x0525
        movx    @dptr,a
        mov     dptr,#0x0bb3
        movx    a,@dptr
        mov     dptr,#0x0526
        movx    @dptr,a
        mov     dptr,#0x0bb4
        movx    a,@dptr
        mov     dptr,#0x0527
        movx    @dptr,a
        lcall   printf_verbose
        clr     a
        mov     dptr,#0x0bb6
        movx    @dptr,a
        mov     dptr,#t_d8e3
        movc    a,@a+dptr
        mov     r7,a
        mov     dptr,#0x0bb1
        movx    a,@dptr
        xrl     a,r7
        jnz     l_ac1d
        mov     dptr,#t_d8e4
        movc    a,@a+dptr
        mov     r7,a
        mov     dptr,#0x0bb2
        movx    a,@dptr
        xrl     a,r7
        jnz     l_ac1d
        mov     r7,a
l_abf2:
        mov     a,r7
        add     a,acc
        add     a,#<t_d8e5
        mov     dpl,a
        clr     a
        addc    a,#>t_d8e5
        mov     dph,a
        clr     a
        movc    a,@a+dptr
        mov     r6,a
        mov     dptr,#0x0bb3
        movx    a,@dptr
        cjne    a,ar6,l_ac18
        mov     a,r7
        add     a,acc
        add     a,#<t_d8e6
        mov     dpl,a
        clr     a
        addc    a,#>t_d8e6
        mov     dph,a
        clr     a
        movc    a,@a+dptr
        mov     r7,a
        ret
l_ac18:
        inc     r7
        mov     a,r7
        cjne    a,#0x01,l_abf2
l_ac1d:
        mov     dptr,#0x04ea
        movx    a,@dptr
        mov     r7,a
        ret

        .org    0xac23
f_ac23:
        mov     r4,ar7
        mov     dptr,#board_type
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r6,a
        mov     dptr,#tx_route
        movx    a,@dptr
        add     a,r6
        mov     r6,a
        mov     dptr,#t_e642
        movc    a,@a+dptr
        xrl     a,r7
        jnz     l_ac59
        mov     dptr,#0xe784
        movx    a,@dptr
        anl     a,#0x7f
        movx    @dptr,a
        mov     dptr,#0xe25a
        movx    a,@dptr
        anl     a,#0xbf
        movx    @dptr,a
        orl     a,#0x08
        movx    @dptr,a
        mov     dptr,#0xe250
        movx    a,@dptr
        anl     a,#0x7f
        movx    @dptr,a
        mov     dptr,#0xf248
        movx    a,@dptr
        anl     a,#0xbf
        movx    @dptr,a
l_ac59:
        mov     a,r6
        mov     dptr,#t_e662
        movc    a,@a+dptr
        xrl     a,r4
        jnz     l_ac80
        mov     dptr,#0xe794
        movx    a,@dptr
        anl     a,#0x7f
        movx    @dptr,a
        mov     dptr,#0xe27a
        movx    a,@dptr
        anl     a,#0xbf
        movx    @dptr,a
        orl     a,#0x08
        movx    @dptr,a
        mov     dptr,#0xe270
        movx    a,@dptr
        anl     a,#0x7f
        movx    @dptr,a
        mov     dptr,#0xf348
        movx    a,@dptr
        anl     a,#0xbf
        movx    @dptr,a
l_ac80:
        mov     a,r4
        dec     a
        jz      l_ac93
        dec     a
        jz      l_ac98
        dec     a
        jz      l_ac9d
        add     a,#0x03
        jnz     l_aca7
        mov     dptr,#0xe70a
        sjmp    l_aca0
l_ac93:
        mov     dptr,#0xe71a
        sjmp    l_aca0
l_ac98:
        mov     dptr,#0xe72a
        sjmp    l_aca0
l_ac9d:
        mov     dptr,#0xe73a
l_aca0:
        movx    a,@dptr
        anl     a,#0xf8
        movx    @dptr,a
        orl     a,#0x05
        movx    @dptr,a
l_aca7:
        ret

        .org    0xaca8
s_aca8:
        .db     0x0d,0x0a
        .ascii  "Aud=2ch"
        .db     0x00
s_acb2:
        .db     0x0d,0x0a
        .ascii  "Aud=5.1ch"
        .db     0x00
s_acbe:
        .db     0x0d,0x0a
        .ascii  "Aud=7.1ch"
        .db     0x00
s_acca:
        .db     0x0d,0x0a
        .ascii  "Aud=pass"
        .db     0x00
s_acd5:
        .db     0x0d,0x0a
        .ascii  "***EEODB***"
        .db     0x00
t_ace3:
        .db     0x09,0x07,0x07,0x09,0x7f,0x07,0x09,0x7f,0x07,0x09,0x7f,0x07,0x0d,0x7f,0x07,0x15
        .db     0x7f,0xc0,0x3d,0x7f,0xc0,0x0f,0x7f,0x07,0x57,0x7f,0x00,0x5f,0x7f,0x00
t_ad01:
        .db     0x00,0x00,0x00
t_ad04:
        .db     0x00,0x00
t_ad06:
        .db     0x00,0x00
t_ad08:
        .db     0x00,0x00
t_ad0a:
        .db     0x00,0x00
t_ad0c:
        .db     0x00,0x00
t_ad0e:
        .db     0x00,0x00
t_ad10:
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
t_ad18:
        .db     0x00,0x00
t_ad1a:
        .db     0x00,0x00
t_ad1c:
        .db     0x00,0x00,0x00,0x00
t_ad20:
        .db     0x00,0x00,0x00,0x00
t_ad24:
        .db     0x00,0x00,0x00,0x00
t_ad28:
        .db     0x00,0x00,0x00,0x00

        .org    0xad2c
f_ad2c:
        mov     dptr,#0x050b
        mov     a,r7
        movx    @dptr,a
        lcall   f_bcdd
        lcall   f_b300
        mov     dptr,#0x050b
        movx    a,@dptr
        mov     r5,a
        clr     a
        mov     r7,a
        lcall   f_49e5
        mov     r7,#0x01
        lcall   f_3260
        mov     r7,#0x02
        lcall   f_3260
        mov     dptr,#0x050b
        movx    a,@dptr
        mov     r5,a
        mov     r7,#0x03
        lcall   f_3265
        mov     dptr,#0x050b
        movx    a,@dptr
        mov     r5,a
        mov     r7,#0x04
        lcall   f_3265
        mov     dptr,#0x050b
        movx    a,@dptr
        mov     r5,a
        mov     r7,#0x05
        lcall   f_3265
        mov     dptr,#0x050b
        movx    a,@dptr
        mov     r5,a
        mov     r7,#0x06
        lcall   f_3265
        mov     dptr,#0x050b
        movx    a,@dptr
        mov     r5,a
        mov     r7,#0x0d
        lcall   f_3265
        mov     dptr,#0x050b
        movx    a,@dptr
        mov     r5,a
        mov     r7,#0x11
        lcall   f_3265
        mov     dptr,#0x050b
        movx    a,@dptr
        mov     r5,a
        mov     r7,#0x12
        lcall   f_3265
        mov     dptr,#0x050b
        movx    a,@dptr
        mov     r5,a
        mov     r7,#0x13
        lcall   f_3265
        mov     dptr,#0x050b
        movx    a,@dptr
        mov     r5,a
        mov     r7,#0x20
        lcall   f_3265
        mov     dptr,#0x050b
        movx    a,@dptr
        mov     r5,a
        mov     r7,#0x78
        ljmp    f_3265

        .org    0xadaf
f_adaf:
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a

        .org    0xadb4
f_adb4:
        mov     dptr,#0x04fd
        mov     a,r7
        movx    @dptr,a
        clr     a
        inc     dptr
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        mov     dptr,#0x04fd
        movx    a,@dptr
        add     a,#<tx_source
        mov     dpl,a
        clr     a
        addc    a,#>tx_source
        mov     dph,a
        movx    a,@dptr
        add     a,#<rx_scdc
        mov     dpl,a
        clr     a
        addc    a,#>rx_scdc
        mov     dph,a
        movx    a,@dptr
        mov     dptr,#0x04fe
        movx    @dptr,a
        jb      acc.1,l_ade0
        anl     a,#0xfe
        movx    @dptr,a
l_ade0:
        mov     dptr,#0x04fd
        movx    a,@dptr
        mov     r7,a
        inc     dptr
        movx    a,@dptr
        anl     a,#0x01
        mov     r5,a
        lcall   f_d4c8
        mov     dptr,#0x04fe
        movx    a,@dptr
        jz      l_ae24
        clr     a
        inc     dptr
        movx    @dptr,a
l_adf6:
        mov     dptr,#0x04fd
        movx    a,@dptr
        mov     r7,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        lcall   f_afad
        mov     r7,#0x02
        mov     r6,#0x00
        lcall   delay_ms
        mov     dptr,#0x04fd
        movx    a,@dptr
        mov     r7,a
        lcall   f_6260
        mov     dptr,#0x04fe
        movx    a,@dptr
        xrl     a,r7
        jz      l_ae2f
        mov     dptr,#0x04ff
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        movx    a,@dptr
        clr     c
        subb    a,#0x05
        jc      l_adf6
        ret
l_ae24:
        mov     dptr,#0x04fd
        movx    a,@dptr
        mov     r7,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        lcall   f_afad
l_ae2f:
        ret

        .org    0xae30
f_ae30:
        mov     dptr,#0x050d
        mov     a,#0x01
        movx    @dptr,a
        clr     a
        movx    @dptr,a
l_ae38:
        mov     dptr,#0x050d
        movx    a,@dptr
        mov     r5,a
        clr     c
        subb    a,#0x04
        jnc     l_aeae
        mov     dptr,#0x053b
        mov     a,#0x01
        movx    @dptr,a
        inc     dptr
        mov     a,#0x05
        movx    @dptr,a
        inc     dptr
        mov     a,#0x0f
        movx    @dptr,a
        mov     r3,#0x01
        mov     r2,#0x05
        mov     r1,#0x0e
        clr     a
        mov     r7,a
        lcall   f_8468
        mov     dptr,#0x050e
        movx    a,@dptr
        jnz     l_aea6
        mov     dptr,#0x050d
        movx    a,@dptr
        mov     r5,a
        mov     dptr,#0x052c
        mov     a,#0x01
        movx    @dptr,a
        inc     dptr
        mov     a,#0x05
        movx    @dptr,a
        inc     dptr
        mov     a,#0x0b
        movx    @dptr,a
        clr     a
        mov     r3,a
        mov     r7,a
        lcall   f_1006
        mov     dptr,#0x050b
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     r4,#0x00
        mov     r5,#0x0a
        lcall   c51_imul
        clr     a
        mov     r5,a
        mov     r3,#0xc0
        mov     r2,#0x27
        mov     r1,#0x09
        mov     r0,a
        clr     c
        lcall   f_0e02
        jnc     l_aea6
        mov     dptr,#0x050d
        movx    a,@dptr
        mov     r7,a
        mov     r3,#0x60
        mov     r2,#0xea
        clr     a
        mov     r5,a
        lcall   f_2408
l_aea6:
        mov     dptr,#0x050d
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        sjmp    l_ae38
l_aeae:
        ret

        .org    0xaeaf
f_aeaf:
        mov     dptr,#0x054b
        mov     a,r6
        movx    @dptr,a
        inc     dptr
        mov     a,r7
        movx    @dptr,a
        inc     dptr
        mov     a,r4
        movx    @dptr,a
        inc     dptr
        mov     a,r5
        movx    @dptr,a
        inc     dptr
        mov     a,r6
        movx    @dptr,a
        inc     dptr
        mov     a,r7
        movx    @dptr,a
        clr     c
        mov     a,r5
        subb    a,r3
        mov     a,r4
        subb    a,r2
        jnc     l_aef8
        mov     dptr,#0x054d
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x054b
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        subb    a,r7
        mov     a,r4
        subb    a,r6
        jnc     l_aee7
        inc     dptr
        inc     dptr
        inc     dptr
        mov     a,r6
        movx    @dptr,a
        inc     dptr
        mov     a,r7
        movx    @dptr,a
l_aee7:
        clr     c
        mov     a,r5
        subb    a,r3
        mov     a,r4
        subb    a,r2
        jc      l_af25
        mov     dptr,#0x054f
        mov     a,r2
        movx    @dptr,a
        inc     dptr
        mov     a,r3
        movx    @dptr,a
        sjmp    l_af25
l_aef8:
        mov     dptr,#0x054b
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        setb    c
        subb    a,r3
        mov     a,r6
        subb    a,r2
        jnc     l_af10
        mov     r5,ar3
        mov     dptr,#0x054f
        mov     a,r2
        movx    @dptr,a
        inc     dptr
        mov     a,r5
        movx    @dptr,a
l_af10:
        mov     dptr,#0x054d
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        clr     c
        mov     a,r7
        subb    a,r5
        mov     a,r6
        subb    a,r4
        jc      l_af25
        inc     dptr
        mov     a,r4
        movx    @dptr,a
        inc     dptr
        mov     a,r5
        movx    @dptr,a
l_af25:
        mov     dptr,#0x054f
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        ret

        .org    0xaf2e
s_af2e:
        .db     0x0d,0x0a
        .ascii  "RX%bxEQ=%bx %bx | %bx %bx | %bx %bx"
        .db     0x00
s_af54:
        .db     0x0d,0x0a
        .ascii  "RX%bx:%bx EQ %.2bx"
        .db     0x00
s_af69:
        .db     0x0d,0x0a
        .ascii  "RX%bx:%bx AnaEQ %.2bx"
        .db     0x00
s_af81:
        .db     0x22
t_af82:
        .db     0x00,0x22,0x04,0x22,0x01,0x22,0x05,0x12,0x00,0x12,0x01,0x12,0x05,0x02,0x01,0x11
        .db     0x00,0x11,0x05,0x01,0x04
t_af97:
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
t_afa2:
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00

        .org    0xafad
f_afad:
        mov     a,r7
        jnz     l_afe8
        mov     dptr,#0xeb06
        movx    a,@dptr
        anl     a,#0xf7
        movx    @dptr,a
        mov     dptr,#0xeb9f
        movx    a,@dptr
        anl     a,#0xbf
        movx    @dptr,a
        mov     dptr,#0xeb09
        movx    a,@dptr
        anl     a,#0x7f
        movx    @dptr,a
        mov     dptr,#0xebd6
        movx    a,@dptr
        anl     a,#0xfe
        movx    @dptr,a
        mov     dptr,#0xeb04
        mov     a,#0xa8
        movx    @dptr,a
        mov     dptr,#0xeb9d
        mov     a,#0x20
        movx    @dptr,a
        mov     dptr,#0xeb9e
        mov     a,#0x01
        movx    @dptr,a
        mov     dptr,#0xebd5
        mov     a,r5
        movx    @dptr,a
        mov     dptr,#0xeb9f
        sjmp    l_b023
l_afe8:
        mov     a,r7
        xrl     a,#0x01
        jnz     l_b029
        mov     dptr,#0xee06
        movx    a,@dptr
        anl     a,#0xf7
        movx    @dptr,a
        mov     dptr,#0xee9f
        movx    a,@dptr
        anl     a,#0xbf
        movx    @dptr,a
        mov     dptr,#0xee09
        movx    a,@dptr
        anl     a,#0x7f
        movx    @dptr,a
        mov     dptr,#0xeed6
        movx    a,@dptr
        anl     a,#0xfe
        movx    @dptr,a
        mov     dptr,#0xee04
        mov     a,#0xa8
        movx    @dptr,a
        mov     dptr,#0xee9d
        mov     a,#0x20
        movx    @dptr,a
        mov     dptr,#0xee9e
        mov     a,#0x01
        movx    @dptr,a
        mov     dptr,#0xeed5
        mov     a,r5
        movx    @dptr,a
        mov     dptr,#0xee9f
l_b023:
        mov     a,#0x88
        movx    @dptr,a
        mov     a,#0x9c
        movx    @dptr,a
l_b029:
        ret

        .org    0xb02a
cec_print_tx:
        clr     a
        mov     r7,a
        lcall   f_dddb
        mov     dptr,#0x0af5
        movx    a,@dptr
        mov     dptr,#0xe1f4
        movx    @dptr,a
        mov     dptr,#0x04f9
        mov     a,#0xe1
        movx    @dptr,a
        inc     dptr
        mov     a,#0xe4
        movx    @dptr,a
        clr     a
        mov     dptr,#0x04f8
        movx    @dptr,a
l_b046:
        mov     dptr,#0x0af5
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x04f8
        movx    a,@dptr
        mov     r6,a
        clr     c
        subb    a,r7
        jnc     l_b0a0
        movx    a,@dptr
        mov     r7,a
        add     a,#<0x0ae5
        mov     dpl,a
        clr     a
        addc    a,#>0x0ae5
        mov     dph,a
        movx    a,@dptr
        mov     r5,a
        mov     dptr,#0x04f9
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,r2
        mov     dph,a
        mov     a,r5
        movx    @dptr,a
        mov     a,r6
        jnz     l_b07d
        mov     r3,#0xff
        mov     r2,#>s_4631
        mov     r1,#<s_4631             ; "CEC_TX: "
        lcall   printf_verbose
l_b07d:
        mov     r3,#0xff
        mov     r2,#>s_463c
        mov     r1,#<s_463c             ; "%.2bx "
        mov     dptr,#0x04f8
        movx    a,@dptr
        add     a,#<0x0ae5
        mov     dpl,a
        clr     a
        addc    a,#>0x0ae5
        mov     dph,a
        movx    a,@dptr
        mov     dptr,#0x0524
        movx    @dptr,a
        lcall   printf_verbose
        mov     dptr,#0x04f8
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        sjmp    l_b046
l_b0a0:
        mov     r7,#0x01
        ljmp    f_dddb

        .org    0xb0a5
f_b0a5:
        mov     r4,ar7
        mov     a,r5
        jnz     l_b0e1
        mov     a,r4
        dec     a
        jz      l_b0ba
        dec     a
        jz      l_b0c2
        dec     a
        jz      l_b0c2
        add     a,#0x03
        jnz     l_b0d3
        sjmp    l_b0ba
l_b0ba:
        mov     dptr,#0xe25b
        mov     a,#0x40
        movx    @dptr,a
        sjmp    l_b0d3
l_b0c2:
        mov     dptr,#0xe270
        movx    a,@dptr
        orl     a,#0x3e
        movx    @dptr,a
        mov     dptr,#0xe25b
        mov     a,#0x40
        movx    @dptr,a
        mov     dptr,#0xe280
        movx    @dptr,a
l_b0d3:
        mov     dptr,#0xe25d
        movx    a,@dptr
        orl     a,#0x80
        movx    @dptr,a
        mov     dptr,#0xe257
        movx    a,@dptr
        anl     a,#0xfc
        movx    @dptr,a
l_b0e1:
        mov     a,r5
        xrl     a,#0x01
        jnz     l_b11f
        mov     a,r4
        dec     a
        jz      l_b0f6
        dec     a
        jz      l_b109
        dec     a
        jz      l_b10b
        add     a,#0x03
        jnz     l_b111
        sjmp    l_b0f6
l_b0f6:
        mov     dptr,#0xe250
        movx    a,@dptr
        orl     a,#0x3e
        movx    @dptr,a
        mov     dptr,#0xe27b
        mov     a,#0x40
        movx    @dptr,a
        mov     dptr,#0xe260
        movx    @dptr,a
        sjmp    l_b111
l_b109:
        sjmp    l_b10b
l_b10b:
        mov     dptr,#0xe27b
        mov     a,#0x40
        movx    @dptr,a
l_b111:
        mov     dptr,#0xe27d
        movx    a,@dptr
        orl     a,#0x80
        movx    @dptr,a
        mov     dptr,#0xe277
        movx    a,@dptr
        anl     a,#0xfc
        movx    @dptr,a
l_b11f:
        ret

        .org    0xb120
cec_print_rx:
        mov     dptr,#0xe1d3
        movx    a,@dptr
        mov     dptr,#0x0ae4
        movx    @dptr,a
        mov     dptr,#0x04f9
        mov     a,#0xe1
        movx    @dptr,a
        inc     dptr
        mov     a,#0xd4
        movx    @dptr,a
        clr     a
        mov     dptr,#0x04f8
        movx    @dptr,a
l_b137:
        mov     dptr,#0x0ae4
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x04f8
        movx    a,@dptr
        mov     r6,a
        clr     c
        subb    a,r7
        jnc     l_b18e
        inc     dptr
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        add     a,r6
        mov     dpl,a
        clr     a
        addc    a,r4
        mov     dph,a
        movx    a,@dptr
        mov     r7,a
        mov     a,#0xd4
        add     a,r6
        mov     dpl,a
        clr     a
        addc    a,#0x0a
        mov     dph,a
        mov     a,r7
        movx    @dptr,a
        mov     a,r6
        jnz     l_b16b
        mov     r3,#0xff
        mov     r2,#>s_4643
        mov     r1,#<s_4643             ; "CEC_RX: "
        lcall   printf_verbose
l_b16b:
        mov     r3,#0xff
        mov     r2,#>s_463c
        mov     r1,#<s_463c             ; "%.2bx "
        mov     dptr,#0x04f8
        movx    a,@dptr
        add     a,#<0x0ad4
        mov     dpl,a
        clr     a
        addc    a,#>0x0ad4
        mov     dph,a
        movx    a,@dptr
        mov     dptr,#0x0524
        movx    @dptr,a
        lcall   printf_verbose
        mov     dptr,#0x04f8
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        sjmp    l_b137
l_b18e:
        mov     dptr,#0xe1f5
        movx    a,@dptr
        orl     a,#0x01
        movx    @dptr,a
        anl     a,#0xfe
        movx    @dptr,a
        ret

        .org    0xb199
f_b199:
        clr     a
        mov     dptr,#0x04f6
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        mov     dptr,#0xe1d2
        movx    a,@dptr
        mov     dptr,#0x04f6
        movx    @dptr,a
        anl     a,#0x7f
        jz      l_b20b
        movx    a,@dptr
        jnb     acc.0,l_b1c1
        clr     a
        mov     r7,a
        lcall   f_dddb
        lcall   f_ded5
        lcall   f_d459
        mov     dptr,#0x04f7
        mov     a,#0x01
        movx    @dptr,a
l_b1c1:
        mov     dptr,#0x04f6
        movx    a,@dptr
        jnb     acc.4,l_b1d1
        lcall   f_d459
        mov     dptr,#0x04f7
        mov     a,#0x01
        movx    @dptr,a
l_b1d1:
        mov     dptr,#0x04f6
        movx    a,@dptr
        jnb     acc.2,l_b1e1
        lcall   f_d459
        mov     dptr,#0x04f7
        mov     a,#0x03
        movx    @dptr,a
l_b1e1:
        mov     dptr,#0x04f6
        movx    a,@dptr
        jnb     acc.3,l_b1f1
        lcall   f_d459
        mov     dptr,#0x04f7
        mov     a,#0x01
        movx    @dptr,a
l_b1f1:
        mov     dptr,#0x04f6
        movx    a,@dptr
        jnb     acc.1,l_b201
        lcall   cec_print_rx
        mov     dptr,#0x04f7
        mov     a,#0x02
        movx    @dptr,a
l_b201:
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r5,a
        mov     r7,#0x01
        lcall   f_d9b2
l_b20b:
        mov     dptr,#0x04f7
        movx    a,@dptr
        mov     r7,a
        ret

        .org    0xb211
f_b211:
        mov     a,r7
        dec     a
        jz      l_b238
        dec     a
        jz      l_b251
        dec     a
        jz      l_b26a
        add     a,#0x03
        jnz     l_b288
        mov     a,r5
        mov     dptr,#0xe210
        cjne    a,#0x01,l_b22f
        movx    a,@dptr
        orl     a,#0xf4
        movx    @dptr,a
        mov     dptr,#0xe217
        sjmp    l_b278
l_b22f:
        movx    a,@dptr
        anl     a,#0x0b
        movx    @dptr,a
        mov     dptr,#0xe217
        sjmp    l_b284
l_b238:
        mov     a,r5
        mov     dptr,#0xe218
        cjne    a,#0x01,l_b248
        movx    a,@dptr
        orl     a,#0xf4
        movx    @dptr,a
        mov     dptr,#0xe21f
        sjmp    l_b278
l_b248:
        movx    a,@dptr
        anl     a,#0x0b
        movx    @dptr,a
        mov     dptr,#0xe21f
        sjmp    l_b284
l_b251:
        mov     a,r5
        mov     dptr,#0xe220
        cjne    a,#0x01,l_b261
        movx    a,@dptr
        orl     a,#0xf4
        movx    @dptr,a
        mov     dptr,#0xe227
        sjmp    l_b278
l_b261:
        movx    a,@dptr
        anl     a,#0x0b
        movx    @dptr,a
        mov     dptr,#0xe227
        sjmp    l_b284
l_b26a:
        mov     a,r5
        mov     dptr,#0xe228
        cjne    a,#0x01,l_b27d
        movx    a,@dptr
        orl     a,#0xf4
        movx    @dptr,a
        mov     dptr,#0xe22f
l_b278:
        movx    a,@dptr
        orl     a,#0xf0
        movx    @dptr,a
        ret
l_b27d:
        movx    a,@dptr
        anl     a,#0x0b
        movx    @dptr,a
        mov     dptr,#0xe22f
l_b284:
        movx    a,@dptr
        anl     a,#0x0f
        movx    @dptr,a
l_b288:
        ret

        .org    0xb289
f_b289:
        mov     dptr,#0x0507
        mov     a,r7
        movx    @dptr,a
        inc     dptr
        mov     a,r5
        movx    @dptr,a
        clr     a
        inc     dptr
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        mov     r5,#0x02
        mov     r7,#0x02
        lcall   f_cbf7
        lcall   f_9c2f
        lcall   f_6537
        lcall   f_4f6c
        lcall   f_ae30
        mov     dptr,#tick
        movx    a,@dptr
        mov     r7,a
        lcall   f_def2
        lcall   f_d923
        mov     r3,#0x01
        mov     r2,#0x05
        mov     r1,#0x09
        mov     r5,#0x04
        clr     a
        mov     r7,a
        lcall   f_66a5
        mov     dptr,#0x0508
        movx    a,@dptr
        mov     r7,a
        lcall   f_d9e9
        clr     a
        mov     r7,a
        lcall   f_a480
        mov     r7,#0x01
        lcall   f_a480
        lcall   f_47ef
        lcall   f_60f1
        mov     dptr,#0x0507
        movx    a,@dptr
        mov     r7,a
        lcall   f_7b87
        lcall   f_6d6f
        mov     dptr,#0x0509
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0508
        movx    a,@dptr
        mov     r5,a
        lcall   f_d86c
        lcall   f_884f
        lcall   f_b61f
        clr     a
        mov     r7,a
        lcall   f_ad2c
        ljmp    l_d940

        .org    0xb300
f_b300:
        mov     r6,#0x00
        mov     r7,#0x20
        mov     r5,#0x00
        mov     r3,#0x01
        mov     r2,#0x05
        mov     r1,#0x10
        lcall   c51_memset
        mov     r6,#0x00
        mov     r7,#0x20
        mov     r5,#0x00
        mov     r3,#0x01
        mov     r2,#0x05
        mov     r1,#0x30
        lcall   c51_memset
        mov     r6,#0x00
        mov     r7,#0x04
        mov     r5,#0x00
        mov     r3,#0x01
        mov     r2,#0x05
        mov     r1,#0x0c
        lcall   c51_memset
        mov     r3,#0x01
        mov     r2,#0x05
        mov     r1,#0x10
        mov     r5,#0x0f
        clr     a
        mov     r7,a
        lcall   f_57d0
        mov     r3,#0x01
        mov     r2,#0x05
        mov     r1,#0x30
        mov     r5,#0x0f
        mov     r7,#0x01
        lcall   f_57d0
        mov     dptr,#0x0553
        mov     a,#0x01
        movx    @dptr,a
        inc     dptr
        mov     a,#0x05
        movx    @dptr,a
        inc     dptr
        mov     a,#0x30
        movx    @dptr,a
        inc     dptr
        mov     a,#0x01
        movx    @dptr,a
        inc     dptr
        mov     a,#0x05
        movx    @dptr,a
        inc     dptr
        mov     a,#0x0c
        movx    @dptr,a
        mov     r3,#0x01
        mov     r2,#0x05
        mov     r1,#0x10
        lcall   f_a62f
        mov     r3,#0x01
        mov     r2,#0x05
        mov     r1,#0x0c
        mov     r7,#0x0f
        ljmp    l_a74d

        .org    0xb375
f_b375:
        clr     a
        mov     r6,a
        mov     r5,a
        mov     a,r7
        mov     b,#0x80
        mul     ab
        add     a,#<0x08aa
        mov     dpl,a
        clr     a
        addc    a,#>0x08aa
        mov     dph,a
        movx    a,@dptr
        jnz     l_b3e6
        mov     a,r7
        mov     b,#0x80
        mul     ab
        add     a,#<0x08ab
        mov     dpl,a
        clr     a
        addc    a,#>0x08ab
        mov     dph,a
        movx    a,@dptr
        cpl     a
        jnz     l_b3e6
        mov     a,r7
        mov     b,#0x80
        mul     ab
        add     a,#<0x08b0
        mov     dpl,a
        clr     a
        addc    a,#>0x08b0
        mov     dph,a
        movx    a,@dptr
        cpl     a
        jnz     l_b3e6
        mov     a,r7
        mov     b,#0x80
        mul     ab
        add     a,#<0x08b1
        mov     dpl,a
        clr     a
        addc    a,#>0x08b1
        mov     dph,a
        movx    a,@dptr
        jnz     l_b3e6
l_b3be:
        mov     a,r7
        mov     b,#0x80
        mul     ab
        add     a,#<0x08aa
        mov     dpl,a
        clr     a
        addc    a,#>0x08aa
        mov     dph,a
        mov     a,dpl
        add     a,r6
        mov     dpl,a
        clr     a
        addc    a,dph
        mov     dph,a
        movx    a,@dptr
        add     a,r5
        mov     r5,a
        inc     r6
        mov     a,r6
        cjne    a,#0x80,l_b3be
        mov     a,r5
        mov     r7,#0x00
        jnz     l_b3e8
        mov     r7,#0x01
        ret
l_b3e6:
        mov     r7,#0x00
l_b3e8:
        ret

        .org    0xb3e9
f_b3e9:
        clr     a
        mov     r6,a
        mov     a,r7
        add     a,#0xfe
        jz      l_b428
        add     a,#0x02
        jnz     l_b459
        mov     a,r5
        jnz     l_b40d
        mov     dptr,#0xf28e
        movx    a,@dptr
        jnb     acc.7,l_b402
        mov     r6,#0x02
        sjmp    l_b459
l_b402:
        mov     dptr,#0xf271
        movx    a,@dptr
        jnb     acc.0,l_b459
        mov     r6,#0x01
        sjmp    l_b459
l_b40d:
        mov     a,r5
        xrl     a,#0x01
        jnz     l_b459
        mov     dptr,#0xf38e
        movx    a,@dptr
        jnb     acc.7,l_b41d
        mov     r6,#0x02
        sjmp    l_b459
l_b41d:
        mov     dptr,#0xf371
        movx    a,@dptr
        jnb     acc.0,l_b459
        mov     r6,#0x01
        sjmp    l_b459
l_b428:
        mov     a,r5
        jnz     l_b441
        mov     dptr,#0xf28e
        movx    a,@dptr
        jnb     acc.7,l_b436
        mov     r6,#0x02
        sjmp    l_b459
l_b436:
        mov     dptr,#0xf271
        movx    a,@dptr
        jnb     acc.0,l_b459
        mov     r6,#0x01
        sjmp    l_b459
l_b441:
        mov     a,r5
        cjne    a,#0x01,l_b459
        mov     dptr,#0xf38e
        movx    a,@dptr
        jnb     acc.7,l_b450
        mov     r6,#0x02
        sjmp    l_b459
l_b450:
        mov     dptr,#0xf371
        movx    a,@dptr
        jnb     acc.0,l_b459
        mov     r6,#0x01
l_b459:
        mov     r7,ar6
        ret

        .org    0xb45c
f_b45c:
        mov     dptr,#0x054c
        mov     a,r3
        movx    @dptr,a
        inc     dptr
        mov     a,r2
        movx    @dptr,a
        inc     dptr
        mov     a,r1
        movx    @dptr,a
        clr     a
        mov     r7,a
l_b469:
        mov     dptr,#0x0552
        movx    a,@dptr
        mov     r6,a
        mov     a,r7
        clr     c
        subb    a,r6
        jnc     l_b4cd
        clr     a
        mov     r6,a
l_b475:
        mov     dptr,#0x0552
        movx    a,@dptr
        mov     r5,a
        mov     a,r6
        clr     c
        subb    a,r5
        jnc     l_b4ac
        mov     dptr,#0x054f
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dpl,r6
        mov     dph,#0x00
        lcall   c51_cldoptr
        mov     r5,a
        mov     dptr,#0x054c
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dpl,r7
        mov     dph,#0x00
        lcall   c51_cldoptr
        xrl     a,r5
        jz      l_b4ac
        inc     r6
        sjmp    l_b475
l_b4ac:
        mov     dptr,#0x0552
        movx    a,@dptr
        mov     r5,a
        mov     a,r6
        clr     c
        subb    a,r5
        jc      l_b4ca
        mov     dptr,#0x054c
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     dpl,r7
        mov     dph,#0x00
        clr     a
        lcall   c51_cstoptr
l_b4ca:
        inc     r7
        sjmp    l_b469
l_b4cd:
        ret

        .org    0xb4ce
f_b4ce:
        mov     r2,#0x00
        mov     r1,#0x81

        .org    0xb4d2
f_b4d2:
        mov     r3,#0x01

        .org    0xb4d4
f_b4d4:
        mov     a,#0x01

        .org    0xb4d6
f_b4d6:
        mov     dptr,#0x0511
        movx    @dptr,a
        clr     a
        mov     r5,a

        .org    0xb4dc
f_b4dc:
        mov     dptr,#0x050d
        mov     a,r3
        movx    @dptr,a
        inc     dptr
        mov     a,r2
        movx    @dptr,a
        inc     dptr
        mov     a,r1
        movx    @dptr,a
        inc     dptr
        mov     a,r5
        movx    @dptr,a
        inc     dptr
        movx    a,@dptr
        jnz     l_b501
        mov     dptr,#0x0510
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x050d
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        lcall   f_d8e7
l_b501:
        mov     dptr,#0x0511
        movx    a,@dptr
        cjne    a,#0x01,l_b51b
        mov     dptr,#0x0510
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x050d
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        lcall   f_d97a
l_b51b:
        mov     dptr,#0x0511
        movx    a,@dptr
        cjne    a,#0x02,l_b535
        mov     dptr,#0x0510
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x050d
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        lcall   f_d996
l_b535:
        mov     dptr,#0x0510
        movx    a,@dptr
        jnz     l_b53e
        lcall   f_d7ac
l_b53e:
        ret

        .org    0xb53f
f_b53f:
        mov     dptr,#0x0518
        mov     a,r7
        movx    @dptr,a
        mov     r1,ar5
        mov     r7,#0x01
        clr     a
        mov     r6,a
        mov     dptr,#0x051b
        movx    a,@dptr
        mov     b,r7
        div     ab
        mov     dptr,#0x051f
        movx    @dptr,a
        clr     a
        mov     r5,a
l_b557:
        mov     dptr,#0x051f
        movx    a,@dptr
        mov     r4,a
        mov     a,r5
        clr     c
        subb    a,r4
        jnc     l_b59b
        mov     dptr,#0x0518
        movx    a,@dptr
        mov     b,#0x80
        mul     ab
        add     a,#<0x074a
        mov     dpl,a
        clr     a
        addc    a,#>0x074a
        mov     dph,a
        mov     a,dpl
        add     a,r3
        mov     dpl,a
        clr     a
        addc    a,dph
        mov     dph,a
        movx    a,@dptr
        mov     r4,a
        clr     c
        subb    a,#0x81
        jc      l_b58d
        mov     a,r4
        setb    c
        subb    a,#0xc0
        jnc     l_b58d
        mov     a,r4
        anl     a,#0x7f
        mov     r4,a
l_b58d:
        mov     a,r1
        cjne    a,ar4,l_b595
        mov     r6,#0x01
        sjmp    l_b59b
l_b595:
        mov     a,r7
        add     a,r3
        mov     r3,a
        inc     r5
        sjmp    l_b557
l_b59b:
        mov     r7,ar3
        mov     dptr,#0x051c
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     a,r7
        lcall   f_0ce3
        mov     r7,ar6
        ret

        .org    0xb5af
f_b5af:
        mov     dptr,#0x0502
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0504
        movx    a,@dptr
        mov     r5,a

        .org    0xb5b9
f_b5b9:
        mov     r6,#0x0b
        mov     a,r7
        dec     a
        jz      l_b5f0
        inc     a
        jnz     l_b61c
        mov     dptr,#0xf264
        movx    a,@dptr
        xrl     a,#0x80
        jnz     l_b61c
        mov     dptr,#0xf265
        movx    a,@dptr
        jnz     l_b61c
        mov     dptr,#0xf266
        movx    a,@dptr
        xrl     a,#0x80
        jnz     l_b61c
        mov     dptr,#0xf267
        movx    a,@dptr
        jnz     l_b61c
        mov     dptr,#0xf268
        movx    a,@dptr
        xrl     a,#0x80
        jnz     l_b61c
        mov     dptr,#0xf269
        movx    a,@dptr
        jnz     l_b61c
        mov     r6,ar5
        sjmp    l_b61c
l_b5f0:
        mov     dptr,#0xf364
        movx    a,@dptr
        xrl     a,#0x80
        jnz     l_b61c
        mov     dptr,#0xf365
        movx    a,@dptr
        jnz     l_b61c
        mov     dptr,#0xf366
        movx    a,@dptr
        cjne    a,#0x80,l_b61c
        mov     dptr,#0xf367
        movx    a,@dptr
        jnz     l_b61c
        mov     dptr,#0xf368
        movx    a,@dptr
        cjne    a,#0x80,l_b61c
        mov     dptr,#0xf369
        movx    a,@dptr
        jnz     l_b61c
        mov     r7,ar5
        mov     r6,ar7
l_b61c:
        mov     r7,ar6
        ret

        .org    0xb61f
f_b61f:
        mov     r0,#0x0b
        mov     r4,#0x05
        mov     r5,#0x01
        mov     r3,#0xff
        mov     r2,#>t_ad0e
        mov     r1,#<t_ad0e
        mov     r6,#0x00
        mov     r7,#0x02
        lcall   c51_copy
        mov     r0,#0x0d
        mov     r4,#0x05
        mov     r5,#0x01
        mov     r3,#0xff
        mov     r2,#>t_ad10
        mov     r1,#<t_ad10
        mov     r6,#0x00
        mov     r7,#0x02
        lcall   c51_copy
        mov     dptr,#0x0561
        mov     a,#0x01
        movx    @dptr,a
        inc     dptr
        mov     a,#0x05
        movx    @dptr,a
        inc     dptr
        mov     a,#0x0d
        movx    @dptr,a
        mov     r3,#0x01
        mov     r2,#0x05
        mov     r1,#0x0b
        mov     r5,#0x05
        clr     a
        mov     r7,a
        lcall   f_9ee8
        mov     dptr,#0x0561
        mov     a,#0x01
        movx    @dptr,a
        inc     dptr
        mov     a,#0x05
        movx    @dptr,a
        inc     dptr
        mov     a,#0x0e
        movx    @dptr,a
        mov     r3,#0x01
        mov     r2,#0x05
        mov     r1,#0x0c
        mov     r5,#0x05
        mov     r7,#0x01
        lcall   f_9ee8
        clr     a
        mov     r7,a
l_b67d:
        mov     dptr,#0x050d
        movx    a,@dptr
        mov     r6,a
        mov     a,r7
        clr     c
        subb    a,r6
        jnc     l_b68a
        inc     r7
        sjmp    l_b67d
l_b68a:
        ret

        .org    0xb68b
f_b68b:
        mov     dptr,#0x04ff
        mov     a,r7
        movx    @dptr,a
        clr     a
        inc     dptr
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        jnz     l_b6a8
        mov     dptr,#0x04ff
        movx    a,@dptr
        mov     r7,a
        lcall   rx_hdcp_unstable
        mov     a,r7
        jz      l_b6a8
        mov     dptr,#0x0501
        mov     a,#0x06
        movx    @dptr,a
l_b6a8:
        mov     dptr,#0x0501
        movx    a,@dptr
        jnz     l_b6c1
        mov     dptr,#0x04ff
        movx    a,@dptr
        mov     r7,a
        clr     a
        mov     r5,a
        lcall   f_bbbd
        mov     a,r7
        jz      l_b6c1
        mov     dptr,#0x0501
        mov     a,#0x02
        movx    @dptr,a
l_b6c1:
        mov     dptr,#0x0501
        movx    a,@dptr
        jnz     l_b6da
        mov     dptr,#0x04ff
        movx    a,@dptr
        mov     r7,a
        clr     a
        mov     r5,a
        lcall   f_b8a1
        mov     a,r7
        jz      l_b6da
        mov     dptr,#0x0501
        mov     a,#0x01
        movx    @dptr,a
l_b6da:
        mov     dptr,#0x0501
        movx    a,@dptr
        setb    c
        subb    a,#0x00
        jc      l_b6eb
        mov     dptr,#0x0500
        mov     a,#0x01
        movx    @dptr,a
        sjmp    l_b6f0
l_b6eb:
        clr     a
        mov     dptr,#0x0500
        movx    @dptr,a
l_b6f0:
        mov     dptr,#0x0500
        movx    a,@dptr
        mov     r7,a
        ret

; データを確定できたら1を返す。
        .org    0xb6f6
rx_lock:
        clr     a
        mov     dptr,#0x04ff
        movx    @dptr,a
        mov     r6,#0xff
        inc     dptr
        mov     a,#0xff
        movx    @dptr,a
        mov     dptr,#board_type
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r1,a
        mov     dptr,#tx_route
        movx    a,@dptr
        add     a,r1
        mov     r5,a
        mov     dptr,#t_e682
        movc    a,@a+dptr
        cjne    a,ar7,l_b71c
        mov     r6,a
        clr     a
        mov     dptr,#0x0500
        movx    @dptr,a
l_b71c:
        mov     a,r5
        mov     dptr,#t_e6a2
        movc    a,@a+dptr
        cjne    a,ar7,l_b72b
        mov     r6,a
        mov     dptr,#0x0500
        mov     a,#0x01
        movx    @dptr,a
l_b72b:
        mov     a,r6
        cpl     a
        jz      l_b75a
        mov     r7,ar6
        mov     dptr,#0x0500
        movx    a,@dptr
        mov     r5,a
        mov     a,#<rx_scdc
        add     a,r6
        mov     dpl,a
        clr     a
        addc    a,#>rx_scdc
        mov     dph,a
        movx    a,@dptr
        anl     a,#0x02
        mov     r3,a
        lcall   rx_eq_scan
        mov     dptr,#0x04ff
        mov     a,r7
        movx    @dptr,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        lcall   f_dcf4
        mov     dptr,#0x0500
        movx    a,@dptr
        mov     r7,a
        lcall   f_da9e
l_b75a:
        mov     dptr,#0x04ff
        movx    a,@dptr
        mov     r7,a
        ret

; アナログCDRを使うときのrx_lock。今の設定では使われない。
        .org    0xb760
rx_lock_ana:
        clr     a
        mov     dptr,#0x04ff
        movx    @dptr,a
        mov     r6,#0xff
        inc     dptr
        mov     a,#0xff
        movx    @dptr,a
        mov     dptr,#board_type
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r1,a
        mov     dptr,#tx_route
        movx    a,@dptr
        add     a,r1
        mov     r5,a
        mov     dptr,#t_e682
        movc    a,@a+dptr
        cjne    a,ar7,l_b786
        mov     r6,a
        clr     a
        mov     dptr,#0x0500
        movx    @dptr,a
l_b786:
        mov     a,r5
        mov     dptr,#t_e6a2
        movc    a,@a+dptr
        cjne    a,ar7,l_b795
        mov     r6,a
        mov     dptr,#0x0500
        mov     a,#0x01
        movx    @dptr,a
l_b795:
        mov     a,r6
        cpl     a
        jz      l_b7c4
        mov     r7,ar6
        mov     dptr,#0x0500
        movx    a,@dptr
        mov     r5,a
        mov     a,#<rx_scdc
        add     a,r6
        mov     dpl,a
        clr     a
        addc    a,#>rx_scdc
        mov     dph,a
        movx    a,@dptr
        anl     a,#0x02
        mov     r3,a
        lcall   rx_ana_eq_scan
        mov     dptr,#0x04ff
        mov     a,r7
        movx    @dptr,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        lcall   f_dcf4
        mov     dptr,#0x0500
        movx    a,@dptr
        mov     r7,a
        lcall   f_da9e
l_b7c4:
        mov     dptr,#0x04ff
        movx    a,@dptr
        mov     r7,a
        ret
l_b7ca:
        clr     a
        mov     r6,a
        mov     dptr,#0xf26d
        movx    a,@dptr
        mov     r5,a
        jnb     acc.7,l_b7d7
        inc     r6
        sjmp    l_b7e1
l_b7d7:
        mov     dptr,#0xf36d
        movx    a,@dptr
        mov     r5,a
        jnb     acc.7,l_b7e1
        mov     r6,#0x01
l_b7e1:
        mov     a,r6
        xrl     a,#0x01
        jnz     l_b80d
        mov     a,r7
        jnz     l_b7f7
        mov     dptr,#0xf232
        movx    a,@dptr
        orl     a,#0x04
        movx    @dptr,a
        mov     dptr,#0xf332
        movx    a,@dptr
        orl     a,#0x04
        movx    @dptr,a
l_b7f7:
        mov     dptr,#0xf23d
        movx    a,@dptr
        anl     a,#0xfe
        movx    @dptr,a
        mov     dptr,#0xf33d
        movx    a,@dptr
        anl     a,#0xfe
        movx    @dptr,a
        mov     r3,#0xff
        mov     r2,#>s_d5a4
        mov     r1,#<s_d5a4             ; "Hdcp Key Valid"
        sjmp    l_b821
l_b80d:
        mov     dptr,#0xf23d
        movx    a,@dptr
        orl     a,#0x01
        movx    @dptr,a
        mov     dptr,#0xf33d
        movx    a,@dptr
        orl     a,#0x01
        movx    @dptr,a
        mov     r3,#0xff
        mov     r2,#>s_d5b5
        mov     r1,#<s_d5b5             ; "Hdcp Key Invalid"
l_b821:
        lcall   printf
        mov     dptr,#0xf210
        movx    a,@dptr
        anl     a,#0xfe
        movx    @dptr,a
        mov     dptr,#0xf310
        movx    a,@dptr
        anl     a,#0xfe
        movx    @dptr,a
        ret

        .org    0xb833
f_b833:
        mov     a,r7
        mov     b,#0x80
        mul     ab
        add     a,#<0x09aa
        mov     dpl,a
        clr     a
        addc    a,#>0x09aa
        mov     dph,a
        movx    a,@dptr
        mov     r6,a
        cjne    a,#0x70,l_b859
        mov     a,r7
        mov     b,#0x80
        mul     ab
        add     a,#<0x09ab
        mov     dpl,a
        clr     a
        addc    a,#>0x09ab
        mov     dph,a
        movx    a,@dptr
        xrl     a,#0x12
        jz      l_b894
l_b859:
        mov     a,r6
        cjne    a,#0x02,l_b870
        mov     a,r7
        mov     b,#0x80
        mul     ab
        add     a,#<0x09ab
        mov     dpl,a
        clr     a
        addc    a,#>0x09ab
        mov     dph,a
        movx    a,@dptr
        xrl     a,#0x03
        jz      l_b894
l_b870:
        mov     a,r7
        mov     b,#0x80
        mul     ab
        add     a,#<0x09aa
        mov     dpl,a
        clr     a
        addc    a,#>0x09aa
        mov     dph,a
        movx    a,@dptr
        cjne    a,#0xf0,l_b897
        mov     a,r7
        mov     b,#0x80
        mul     ab
        add     a,#<0x09ab
        mov     dpl,a
        clr     a
        addc    a,#>0x09ab
        mov     dph,a
        movx    a,@dptr
        cjne    a,#0x02,l_b897
l_b894:
        mov     r7,#0x01
        ret
l_b897:
        mov     r7,#0x00
        ret

        .org    0xb89a
f_b89a:
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        mov     r5,#0x01

        .org    0xb8a1
f_b8a1:
        clr     a
        mov     dptr,#0x0502
        movx    @dptr,a
        inc     dptr
        mov     a,#0xff
        movx    @dptr,a
        mov     a,r5
        jnz     l_b8ed
        mov     dptr,#board_type
        movx    a,@dptr
        mov     r1,a
        swap    a
        anl     a,#0xf0
        mov     r6,a
        mov     dptr,#tx_route
        movx    a,@dptr
        add     a,r6
        mov     r6,a
        mov     dptr,#t_e602
        movc    a,@a+dptr
        cjne    a,ar7,l_b8c8
        clr     a
        mov     dptr,#0x0503
        movx    @dptr,a
l_b8c8:
        mov     a,r6
        mov     dptr,#t_e622
        movc    a,@a+dptr
        cjne    a,ar7,l_b8d6
        mov     dptr,#0x0503
        mov     a,#0x01
        movx    @dptr,a
l_b8d6:
        mov     dptr,#0x0503
        movx    a,@dptr
        mov     r7,a
        cpl     a
        jz      l_b8fb
        lcall   f_d82c
        mov     dptr,#0x0502
        mov     a,r7
        movx    @dptr,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     r5,#0x01
        sjmp    l_b8f8
l_b8ed:
        mov     r5,#0x01
        clr     a
        mov     r7,a
        lcall   f_d07d
        mov     r5,#0x01
        mov     r7,#0x01
l_b8f8:
        lcall   f_d07d
l_b8fb:
        mov     dptr,#0x0502
        movx    a,@dptr
        mov     r7,a
        ret

        .org    0xb901
f_b901:
        mov     r6,ar7
        mov     a,r6
        mov     dptr,#t_e702
        movc    a,@a+dptr
        mov     r7,a
        lcall   f_dc3c
        mov     a,r6
        mov     dptr,#t_e722
        movc    a,@a+dptr
        mov     r7,a
        lcall   f_dc53
        mov     a,r6
        mov     dptr,#t_e6c2
        movc    a,@a+dptr
        mov     r7,a
        lcall   f_cd97
        mov     a,r6
        mov     dptr,#t_e6e2
        movc    a,@a+dptr
        mov     r7,a
        lcall   f_cdcb
        mov     a,r6
        mov     dptr,#t_e702
        movc    a,@a+dptr
        mov     r7,a
        lcall   f_dc6a
        mov     a,r6
        mov     dptr,#t_e722
        movc    a,@a+dptr
        mov     r7,a
        lcall   f_dc81
        mov     a,r6
        mov     dptr,#t_e742
        movc    a,@a+dptr
        mov     r7,a
        lcall   f_dc98
        mov     a,r6
        mov     dptr,#t_e762
        movc    a,@a+dptr
        mov     r7,a
        lcall   f_dcaf
        mov     a,r6
        mov     dptr,#t_e782
        movc    a,@a+dptr
        mov     r7,a
        lcall   f_dcc6
        mov     a,r6
        mov     dptr,#t_e8c2
        movc    a,@a+dptr
        mov     r7,a
        lcall   f_dcdd
        mov     r7,ar6
        clr     a
        mov     r5,a
        lcall   f_d1bf
        ljmp    l_d1ec

        .org    0xb967
rx_pll_reset_hw:
        clr     a
        mov     dptr,#0x0500
        movx    @dptr,a
        mov     a,r7
        dec     a
        jz      l_b99d
        inc     a
        jnz     l_b9cc
        mov     dptr,#0xe114
        movx    a,@dptr
        anl     a,#0xfb
        movx    @dptr,a
        orl     a,#0x04
        movx    @dptr,a
        mov     r7,#0x0a
        mov     r6,#0x00
        lcall   delay_ms
        mov     dptr,#0xe114
        movx    a,@dptr
        anl     a,#0xfd
        movx    @dptr,a
        orl     a,#0x02
        movx    @dptr,a
        mov     dptr,#0xe173
        movx    a,@dptr
        anl     a,#0xfe
        movx    @dptr,a
        orl     a,#0x01
        movx    @dptr,a
        mov     dptr,#0xe780
        sjmp    l_b9c5
l_b99d:
        mov     dptr,#0xe114
        movx    a,@dptr
        anl     a,#0xbf
        movx    @dptr,a
        orl     a,#0x40
        movx    @dptr,a
        mov     r7,#0x0a
        mov     r6,#0x00
        lcall   delay_ms
        mov     dptr,#0xe114
        movx    a,@dptr
        anl     a,#0xdf
        movx    @dptr,a
        orl     a,#0x20
        movx    @dptr,a
        mov     dptr,#0xe173
        movx    a,@dptr
        anl     a,#0xfd
        movx    @dptr,a
        orl     a,#0x02
        movx    @dptr,a
        mov     dptr,#0xe790
l_b9c5:
        movx    a,@dptr
        anl     a,#0x7f
        movx    @dptr,a
        orl     a,#0x80
        movx    @dptr,a
l_b9cc:
        ret

        .org    0xb9cd
s_b9cd:
        .db     0x0d,0x0a
        .ascii  "erase flash"
        .db     0x00
s_b9db:
        .db     0x0d,0x0a
        .ascii  "write flash group%bx"
        .db     0x00
t_b9f2:
        .db     0xff,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
t_ba12:
        .db     0xff,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00

        .org    0xba32
f_ba32:
        mov     r4,ar7
        mov     r1,ar5
        mov     a,r4
        cpl     a
        jz      l_ba96
        mov     a,r4
        clr     c
        subb    a,#0x08
        jnc     l_ba68
        mov     a,#0x01
        mov     r0,ar4
        inc     r0
        sjmp    l_ba49
l_ba47:
        clr     c
        rlc     a
l_ba49:
        djnz    r0,l_ba47
        mov     r3,a
        mov     a,r1
        mov     dptr,#0x0bff
        jnz     l_ba5c
        movx    a,@dptr
        mov     r7,a
        mov     a,r3
        cpl     a
        mov     r6,a
        mov     a,r7
        anl     a,r6
        movx    @dptr,a
        sjmp    l_ba5f
l_ba5c:
        movx    a,@dptr
        orl     a,r3
        movx    @dptr,a
l_ba5f:
        mov     dptr,#0x0bff
        movx    a,@dptr
        mov     r7,a
        mov     a,#0x44
        sjmp    l_ba92
l_ba68:
        mov     a,r4
        add     a,#0xf8
        mov     r7,a
        mov     a,#0x01
        mov     r0,ar7
        inc     r0
        sjmp    l_ba75
l_ba73:
        clr     c
        rlc     a
l_ba75:
        djnz    r0,l_ba73
        mov     r3,a
        mov     a,r1
        mov     dptr,#0x0bfe
        jnz     l_ba88
        movx    a,@dptr
        mov     r7,a
        mov     a,r3
        cpl     a
        mov     r6,a
        mov     a,r7
        anl     a,r6
        movx    @dptr,a
        sjmp    l_ba8b
l_ba88:
        movx    a,@dptr
        orl     a,r3
        movx    @dptr,a
l_ba8b:
        mov     dptr,#0x0bfe
        movx    a,@dptr
        mov     r7,a
        mov     a,#0x46
l_ba92:
        mov     r6,a
        lcall   f_dd4b
l_ba96:
        ret
timer0_isr:
        push    acc
        push    b
        push    dph
        push    dpl
        push    psw
        mov     psw,#0x00
        push    ar0
        push    ar1
        push    ar2
        push    ar3
        push    ar4
        push    ar5
        push    ar6
        push    ar7
        mov     th0,#0xfd
        mov     tl0,#0xf7
        mov     dptr,#tick
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        add     a,#0x01
        mov     r7,a
        clr     a
        addc    a,r6
        mov     r6,a
        clr     a
        addc    a,r5
        mov     r5,a
        clr     a
        addc    a,r4
        mov     r4,a
        mov     dptr,#tick
        lcall   c51_lstxdata
        lcall   f_3707
        lcall   f_c3b8
        pop     ar7
        pop     ar6
        pop     ar5
        pop     ar4
        pop     ar3
        pop     ar2
        pop     ar1
        pop     ar0
        pop     psw
        pop     dpl
        pop     dph
        pop     b
        pop     acc
        reti

; GPIOを読む。引数r7=番号。
        .org    0xbafa
gpio_read:
        mov     a,r7
        setb    c
        subb    a,#0x27
        jc      l_bb03
        mov     r7,#0x01
        ret
l_bb03:
        mov     a,r7
        rrc     a
        rrc     a
        rrc     a
        anl     a,#0x1f
        mov     r6,a
        mov     a,r7
        anl     a,#0x07
        mov     r7,a
        mov     a,r6
        dec     a
        jz      l_bb26
        dec     a
        jz      l_bb2d
        dec     a
        jz      l_bb34
        dec     a
        jz      l_bb3b
        add     a,#0x04
        jnz     l_bb40
        mov     dptr,#0xe5b5
        movx    a,@dptr
        mov     r5,a
        sjmp    l_bb40
l_bb26:
        mov     dptr,#0xe5b4
        movx    a,@dptr
        mov     r5,a
        sjmp    l_bb40
l_bb2d:
        mov     dptr,#0xe5b3
        movx    a,@dptr
        mov     r5,a
        sjmp    l_bb40
l_bb34:
        mov     dptr,#0xe5b2
        movx    a,@dptr
        mov     r5,a
        sjmp    l_bb40
l_bb3b:
        mov     dptr,#0xe5b1
        movx    a,@dptr
        mov     r5,a
l_bb40:
        mov     a,#0x01
        mov     r6,#0x00
        mov     r0,ar7
        inc     r0
        sjmp    l_bb4e
l_bb49:
        clr     c
        rlc     a
        xch     a,r6
        rlc     a
        xch     a,r6
l_bb4e:
        djnz    r0,l_bb49
        mov     r7,a
        mov     a,r5
        mov     r3,a
        mov     a,r7
        anl     a,r3
        mov     r7,#0x00
        jz      l_bb5b
        mov     r7,#0x01
l_bb5b:
        ret

        .org    0xbb5c
f_bb5c:
        clr     a
        mov     dptr,#0xe396
        movx    @dptr,a
        mov     dptr,#0xf248
        movx    a,@dptr
        anl     a,#0xbf
        movx    @dptr,a
        mov     dptr,#0xf348
        movx    a,@dptr
        anl     a,#0xbf
        movx    @dptr,a
        mov     dptr,#0xf24f
        movx    a,@dptr
        anl     a,#0xdf
        mov     r7,a
        movx    @dptr,a
        mov     dptr,#0xf34f
        movx    a,@dptr
        anl     a,#0xdf
        mov     r6,a
        movx    @dptr,a
        mov     a,r7
        anl     a,#0xbf
        mov     dptr,#0xf24f
        movx    @dptr,a
        mov     a,r6
        anl     a,#0xbf
        mov     dptr,#0xf34f
        movx    @dptr,a
        clr     a
        mov     dptr,#0xe2f8
        movx    @dptr,a
        mov     dptr,#0xe2fa
        movx    @dptr,a
        mov     dptr,#0xe2fc
        movx    @dptr,a
        mov     dptr,#0xe2fe
        movx    @dptr,a
        mov     dptr,#0xf315
        mov     a,#0xd4
        movx    @dptr,a
        mov     dptr,#0xf215
        movx    @dptr,a
        mov     dptr,#0xe25e
        mov     a,#0x02
        movx    @dptr,a
        mov     dptr,#0xe27e
        movx    @dptr,a
        mov     dptr,#0xe551
        mov     a,#0x04
        movx    @dptr,a
        mov     dptr,#0xe561
        movx    @dptr,a
        ret

        .org    0xbbbd
f_bbbd:
        clr     a
        mov     dptr,#0x0502
        movx    @dptr,a
        inc     dptr
        mov     a,#0xff
        movx    @dptr,a
        mov     a,r5
        jnz     l_bc09
        mov     dptr,#board_type
        movx    a,@dptr
        mov     r1,a
        swap    a
        anl     a,#0xf0
        mov     r6,a
        mov     dptr,#tx_route
        movx    a,@dptr
        add     a,r6
        mov     r6,a
        mov     dptr,#t_e682
        movc    a,@a+dptr
        cjne    a,ar7,l_bbe4
        clr     a
        mov     dptr,#0x0503
        movx    @dptr,a
l_bbe4:
        mov     a,r6
        mov     dptr,#t_e6a2
        movc    a,@a+dptr
        cjne    a,ar7,l_bbf2
        mov     dptr,#0x0503
        mov     a,#0x01
        movx    @dptr,a
l_bbf2:
        mov     dptr,#0x0503
        movx    a,@dptr
        mov     r7,a
        cpl     a
        jz      l_bc17
        lcall   f_d76a
        mov     dptr,#0x0502
        mov     a,r7
        movx    @dptr,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     r5,#0x01
        sjmp    l_bc14
l_bc09:
        mov     r5,#0x01
        clr     a
        mov     r7,a
        lcall   f_c6e8
        mov     r5,#0x01
        mov     r7,#0x01
l_bc14:
        lcall   f_c6e8
l_bc17:
        mov     dptr,#0x0502
        movx    a,@dptr
        mov     r7,a
        ret

        .org    0xbc1d
f_bc1d:
        clr     a
        mov     dptr,#0x04ff
        movx    @dptr,a
        inc     dptr
        mov     a,#0xff
        movx    @dptr,a
        mov     a,r5
        jnz     l_bc69
        mov     dptr,#board_type
        movx    a,@dptr
        mov     r1,a
        swap    a
        anl     a,#0xf0
        mov     r6,a
        mov     dptr,#tx_route
        movx    a,@dptr
        add     a,r6
        mov     r6,a
        mov     dptr,#t_e642
        movc    a,@a+dptr
        cjne    a,ar7,l_bc44
        clr     a
        mov     dptr,#0x0500
        movx    @dptr,a
l_bc44:
        mov     a,r6
        mov     dptr,#t_e662
        movc    a,@a+dptr
        cjne    a,ar7,l_bc52
        mov     dptr,#0x0500
        mov     a,#0x01
        movx    @dptr,a
l_bc52:
        mov     dptr,#0x0500
        movx    a,@dptr
        mov     r7,a
        cpl     a
        jz      l_bc77
        lcall   f_d7cc
        mov     dptr,#0x04ff
        mov     a,r7
        movx    @dptr,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     r5,#0x01
        sjmp    l_bc74
l_bc69:
        mov     r5,#0x01
        clr     a
        mov     r7,a
        lcall   f_d04e
        mov     r5,#0x01
        mov     r7,#0x01
l_bc74:
        lcall   f_d04e
l_bc77:
        mov     dptr,#0x04ff
        movx    a,@dptr
        mov     r7,a
        ret

        .org    0xbc7d
f_bc7d:
        clr     a
        mov     dptr,#0x04ff
        movx    @dptr,a
        inc     dptr
        mov     a,#0xff
        movx    @dptr,a
        mov     a,r5
        jnz     l_bcc9
        mov     dptr,#board_type
        movx    a,@dptr
        mov     r1,a
        swap    a
        anl     a,#0xf0
        mov     r6,a
        mov     dptr,#tx_route
        movx    a,@dptr
        add     a,r6
        mov     r6,a
        mov     dptr,#t_e642
        movc    a,@a+dptr
        cjne    a,ar7,l_bca4
        clr     a
        mov     dptr,#0x0500
        movx    @dptr,a
l_bca4:
        mov     a,r6
        mov     dptr,#t_e662
        movc    a,@a+dptr
        cjne    a,ar7,l_bcb2
        mov     dptr,#0x0500
        mov     a,#0x01
        movx    @dptr,a
l_bcb2:
        mov     dptr,#0x0500
        movx    a,@dptr
        mov     r7,a
        cpl     a
        jz      l_bcd7
        lcall   f_d7ec
        mov     dptr,#0x04ff
        mov     a,r7
        movx    @dptr,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     r5,#0x01
        sjmp    l_bcd4
l_bcc9:
        mov     r5,#0x01
        clr     a
        mov     r7,a
        lcall   f_d01f
        mov     r5,#0x01
        mov     r7,#0x01
l_bcd4:
        lcall   f_d01f
l_bcd7:
        mov     dptr,#0x04ff
        movx    a,@dptr
        mov     r7,a
        ret

        .org    0xbcdd
f_bcdd:
        mov     r6,#0x00
        mov     r7,#0x20
        mov     r5,#0x00
        mov     r3,#0x01
        mov     r2,#0x05
        mov     r1,#0x0c
        lcall   c51_memset
        mov     r6,#0x00
        mov     r7,#0x20
        mov     r5,#0x00
        mov     r3,#0x01
        mov     r2,#0x05
        mov     r1,#0x2c
        lcall   c51_memset
        mov     r3,#0x01
        mov     r2,#0x05
        mov     r1,#0x0c
        mov     r5,#0x0e
        clr     a
        mov     r7,a
        lcall   f_7f05
        mov     r3,#0x01
        mov     r2,#0x05
        mov     r1,#0x2c
        mov     r5,#0x0e
        mov     r7,#0x01
        lcall   f_7f05
        mov     dptr,#0x054f
        mov     a,#0x01
        movx    @dptr,a
        inc     dptr
        mov     a,#0x05
        movx    @dptr,a
        inc     dptr
        mov     a,#0x2c
        movx    @dptr,a
        inc     dptr
        mov     a,#0x20
        movx    @dptr,a
        mov     r3,#0x01
        mov     r2,#0x05
        mov     r1,#0x0c
        lcall   f_b45c
        mov     r3,#0x01
        mov     r2,#0x05
        mov     r1,#0x0c
        mov     r7,#0x0e
        ljmp    l_a74d

        .org    0xbd3b
f_bd3b:
        mov     dptr,#0x04ff
        mov     a,r7
        movx    @dptr,a
        lcall   f_d3e8
        mov     dptr,#board_type
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r7,a
        mov     dptr,#tx_route
        movx    a,@dptr
        add     a,r7
        mov     dptr,#t_e642
        movc    a,@a+dptr
        mov     r6,a
        mov     dptr,#0x04ff
        movx    a,@dptr
        mov     r7,a
        cjne    a,ar6,l_bd6c
        clr     a
        mov     r5,a
        lcall   f_b0a5
        clr     a
        mov     r7,a
        lcall   f_cf5e
        clr     a
        mov     r7,a
        lcall   f_d905
l_bd6c:
        mov     dptr,#board_type
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r7,a
        mov     dptr,#tx_route
        movx    a,@dptr
        add     a,r7
        mov     dptr,#t_e662
        movc    a,@a+dptr
        mov     r6,a
        mov     dptr,#0x04ff
        movx    a,@dptr
        mov     r7,a
        cjne    a,ar6,l_bd95
        mov     r5,#0x01
        lcall   f_b0a5
        mov     r7,#0x01
        lcall   f_cf5e
        mov     r7,#0x01
        lcall   f_d905
l_bd95:
        ret

        .org    0xbd96
f_bd96:
        clr     a
        mov     dptr,#0x04ff
        movx    @dptr,a
        inc     dptr
        mov     a,#0xff
        movx    @dptr,a
        mov     dptr,#board_type
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r1,a
        mov     dptr,#tx_route
        movx    a,@dptr
        add     a,r1
        mov     r6,a
        mov     dptr,#t_e642
        movc    a,@a+dptr
        cjne    a,ar7,l_bdb9
        clr     a
        mov     dptr,#0x0500
        movx    @dptr,a
l_bdb9:
        mov     a,r6
        mov     dptr,#t_e662
        movc    a,@a+dptr
        cjne    a,ar7,l_bdc7
        mov     dptr,#0x0500
        mov     a,#0x01
        movx    @dptr,a
l_bdc7:
        mov     dptr,#0x0500
        movx    a,@dptr
        mov     r7,a
        cpl     a
        jz      l_bde7
        mov     a,r5
        jnz     l_bddd
        mov     r5,a
        lcall   f_7692
        mov     dptr,#0x04ff
        mov     a,r7
        movx    @dptr,a
        sjmp    l_bde7
l_bddd:
        mov     dptr,#0x0500
        movx    a,@dptr
        mov     r7,a
        mov     r5,#0x01
        lcall   f_7692
l_bde7:
        mov     dptr,#0x04ff
        movx    a,@dptr
        mov     r7,a
        ret

        .org    0xbded
f_bded:
        clr     a
        mov     r6,a
        mov     a,r7
        dec     a
        jz      l_be1c
        inc     a
        jnz     l_be40
        mov     dptr,#0xe787
        movx    a,@dptr
        jnb     acc.1,l_be40
        mov     dptr,#0xe77e
        movx    a,@dptr
        jnb     acc.7,l_be40
        mov     r6,#0x01
        mov     dptr,#0xe255
        movx    a,@dptr
        orl     a,#0x08
        movx    @dptr,a
        anl     a,#0xf7
        movx    @dptr,a
        mov     dptr,#0xe173
        movx    a,@dptr
        anl     a,#0xfb
        movx    @dptr,a
        orl     a,#0x04
        movx    @dptr,a
        sjmp    l_be40
l_be1c:
        mov     dptr,#0xe797
        movx    a,@dptr
        jnb     acc.1,l_be40
        mov     dptr,#0xe77f
        movx    a,@dptr
        jnb     acc.7,l_be40
        mov     r6,#0x01
        mov     dptr,#0xe275
        movx    a,@dptr
        orl     a,#0x08
        movx    @dptr,a
        anl     a,#0xf7
        movx    @dptr,a
        mov     dptr,#0xe173
        movx    a,@dptr
        anl     a,#0xf7
        movx    @dptr,a
        orl     a,#0x08
        movx    @dptr,a
l_be40:
        mov     r7,ar6
        ret

        .org    0xbe43
f_be43:
        clr     a
        mov     r6,a
        mov     r5,a
        mov     a,r7
        mov     b,#0x80
        mul     ab
        add     a,#<0x074a
        mov     dpl,a
        clr     a
        addc    a,#>0x074a
        mov     dph,a
        movx    a,@dptr
        xrl     a,#0x02
        jnz     l_be94
        mov     a,r7
        mov     b,#0x80
        mul     ab
        add     a,#<0x074b
        mov     dpl,a
        clr     a
        addc    a,#>0x074b
        mov     dph,a
        movx    a,@dptr
        xrl     a,#0x03
        jnz     l_be94
l_be6c:
        mov     a,r7
        mov     b,#0x80
        mul     ab
        add     a,#<0x074a
        mov     dpl,a
        clr     a
        addc    a,#>0x074a
        mov     dph,a
        mov     a,dpl
        add     a,r6
        mov     dpl,a
        clr     a
        addc    a,dph
        mov     dph,a
        movx    a,@dptr
        add     a,r5
        mov     r5,a
        inc     r6
        mov     a,r6
        cjne    a,#0x80,l_be6c
        mov     a,r5
        mov     r7,#0x00
        jnz     l_be96
        mov     r7,#0x01
        ret
l_be94:
        mov     r7,#0x00
l_be96:
        ret

        .org    0xbe97
f_be97:
        clr     a
        mov     r7,a
        lcall   f_ddec
        clr     a
        mov     r7,a
        lcall   f_d8aa
        mov     dptr,#0xe210
        mov     a,#0xf5
        movx    @dptr,a
        mov     dptr,#0xe211
        mov     a,#0x30
        movx    @dptr,a
        mov     dptr,#0xe217
        mov     a,#0xf0
        movx    @dptr,a
        mov     dptr,#0xe218
        mov     a,#0xf5
        movx    @dptr,a
        mov     dptr,#0xe219
        mov     a,#0x30
        movx    @dptr,a
        mov     dptr,#0xe21f
        mov     a,#0xf0
        movx    @dptr,a
        mov     dptr,#0xe220
        mov     a,#0xf5
        movx    @dptr,a
        mov     dptr,#0xe221
        mov     a,#0x30
        movx    @dptr,a
        mov     dptr,#0xe227
        mov     a,#0xf0
        movx    @dptr,a
        mov     dptr,#0xe228
        mov     a,#0xf5
        movx    @dptr,a
        mov     dptr,#0xe229
        mov     a,#0x30
        movx    @dptr,a
        mov     dptr,#0xe22f
        mov     a,#0xf0
        movx    @dptr,a
        ret

; ポートのHPDにつながるGPIOへ出力する。
        .org    0xbeea
rx_hpd_gpio:
        mov     dptr,#0x0501
        mov     a,r5
        movx    @dptr,a
        mov     a,r7
        dec     a
        jz      l_beff
        dec     a
        jz      l_bf01
        dec     a
        jz      l_beff
        add     a,#0x03
        jnz     l_bf13
        sjmp    l_bf0a
l_beff:
        sjmp    l_bf0a
l_bf01:
        mov     dptr,#0x0501
        movx    a,@dptr
        mov     r5,a
        mov     r7,#0x16
        sjmp    l_bf38
l_bf0a:
        mov     dptr,#0x0501
        movx    a,@dptr
        mov     r5,a
        mov     r7,#0xff
        sjmp    l_bf38
l_bf13:
        mov     dptr,#0x0501
        movx    a,@dptr
        mov     r5,a
        mov     r7,#0xff
        lcall   gpio_write
        mov     dptr,#0x0501
        movx    a,@dptr
        mov     r5,a
        mov     r7,#0xff
        lcall   gpio_write
        mov     dptr,#0x0501
        movx    a,@dptr
        mov     r5,a
        mov     r7,#0x16
        lcall   gpio_write
        mov     dptr,#0x0501
        movx    a,@dptr
        mov     r5,a
        mov     r7,#0xff
l_bf38:
        lcall   gpio_write
        ret

; 出力を止める。
        .org    0xbf3c
tx_stop:
        mov     dptr,#0x04ff
        mov     a,r7
        movx    @dptr,a
        clr     a
        mov     r5,a
        lcall   f_d632
        mov     dptr,#0x04ff
        movx    a,@dptr
        mov     r7,a
        clr     a
        mov     r5,a
        lcall   f_d4ed
        mov     dptr,#0x04ff
        movx    a,@dptr
        mov     r7,a
        clr     a
        mov     r5,a
        lcall   f_d512
        mov     dptr,#0x04ff
        movx    a,@dptr
        mov     r5,a
        clr     a
        mov     r7,a
        lcall   f_dec3
        mov     dptr,#0x04ff
        movx    a,@dptr
        mov     r7,a
        clr     a
        mov     r5,a
        lcall   f_835b
        mov     dptr,#0x04ff
        movx    a,@dptr
        mov     r7,a
        mov     r3,#0x03
        clr     a
        mov     r5,a
        lcall   f_a7da
        mov     dptr,#0x04ff
        movx    a,@dptr
        mov     r7,a
        mov     r5,#0x01
        lcall   f_d78c
        mov     dptr,#0x04ff
        movx    a,@dptr
        mov     r7,a
        mov     r5,#0x01
        ljmp    f_930f

        .org    0xbf8e
rx_pll_locked_hw:
        clr     a
        mov     r6,a
        mov     a,r7
        dec     a
        jz      l_bfb8
        inc     a
        jnz     l_bfdd
        mov     dptr,#0xe787
        movx    a,@dptr
        jnb     acc.1,l_bfdd
        mov     dptr,#0xe77e
        movx    a,@dptr
        mov     r4,a
        jnb     acc.7,l_bfdd
        mov     dptr,#0xe255
        movx    a,@dptr
        orl     a,#0x08
        movx    @dptr,a
        anl     a,#0xf7
        movx    @dptr,a
        mov     a,r4
        anl     a,#0x03
        mov     dptr,#0xe257
        sjmp    l_bfd7
l_bfb8:
        mov     dptr,#0xe797
        movx    a,@dptr
        jnb     acc.1,l_bfdd
        mov     dptr,#0xe77f
        movx    a,@dptr
        mov     r4,a
        jnb     acc.7,l_bfdd
        mov     dptr,#0xe275
        movx    a,@dptr
        orl     a,#0x08
        movx    @dptr,a
        anl     a,#0xf7
        movx    @dptr,a
        mov     a,r4
        anl     a,#0x03
        mov     dptr,#0xe277
l_bfd7:
        movx    @dptr,a
        orl     a,#0x20
        movx    @dptr,a
        mov     r6,#0x01
l_bfdd:
        mov     r7,ar6
        ret

        .org    0xbfe0
f_bfe0:
        mov     dptr,#0x04f8
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x04fa
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r3,a
        mov     a,r7
        dec     a
        jz      l_c013
        inc     a
        jnz     l_c031
        mov     dptr,#0xe303
        mov     a,r5
        movx    @dptr,a
        mov     dptr,#0xe305
        movx    @dptr,a
        mov     dptr,#0xe307
        movx    @dptr,a
        mov     dptr,#0xe309
        movx    @dptr,a
        mov     dptr,#0xe306
        mov     a,r3
        movx    @dptr,a
        mov     dptr,#0xe308
        movx    @dptr,a
        mov     dptr,#0xe30a
        movx    @dptr,a
        ret
l_c013:
        mov     dptr,#0xe313
        mov     a,r5
        movx    @dptr,a
        mov     dptr,#0xe315
        movx    @dptr,a
        mov     dptr,#0xe317
        movx    @dptr,a
        mov     dptr,#0xe319
        movx    @dptr,a
        mov     dptr,#0xe316
        mov     a,r3
        movx    @dptr,a
        mov     dptr,#0xe318
        movx    @dptr,a
        mov     dptr,#0xe31a
        movx    @dptr,a
l_c031:
        ret

        .org    0xc032
f_c032:
        mov     dptr,#0x0529
        mov     a,r3
        movx    @dptr,a
        inc     dptr
        mov     a,r2
        movx    @dptr,a
        inc     dptr
        mov     a,r1
        movx    @dptr,a
        mov     r6,#0x00
        mov     r3,#0x03
        mov     r2,#0x00
        clr     a
        mov     r5,a
        mov     r4,a
        lcall   f_aeaf
        mov     a,r7
        mov     b,#0x12
        mul     ab
        add     a,#0xe0
        mov     r1,a
        mov     a,#0x08
        addc    a,b
        mov     r2,a
        mov     dptr,#0x052c
        mov     a,#0x01
        movx    @dptr,a
        inc     dptr
        mov     a,r2
        movx    @dptr,a
        inc     dptr
        mov     a,r1
        movx    @dptr,a
        mov     dptr,#0x052c
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r0,a
        mov     r4,ar2
        mov     r5,ar3
        mov     dptr,#0x0529
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        mov     r6,#0x00
        mov     r7,#0x12
        ljmp    c51_copy

        .org    0xc083
f_c083:
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        clr     a
        mov     r5,a

        .org    0xc08a
f_c08a:
        mov     dptr,#0x0500
        mov     a,r5
        movx    @dptr,a
        mov     dptr,#0x04ff
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#board_type
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r6,a
        mov     dptr,#tx_route
        movx    a,@dptr
        add     a,r6
        mov     dptr,#t_e642
        movc    a,@a+dptr
        cjne    a,ar7,l_c0b2
        mov     dptr,#0x0500
        movx    a,@dptr
        mov     r5,a
        clr     a
        mov     r7,a
        lcall   f_d655
l_c0b2:
        mov     dptr,#board_type
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r7,a
        mov     dptr,#tx_route
        movx    a,@dptr
        add     a,r7
        mov     dptr,#t_e662
        movc    a,@a+dptr
        mov     r7,a
        mov     dptr,#0x04ff
        movx    a,@dptr
        cjne    a,ar7,l_c0d3
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        mov     r7,#0x01
        lcall   f_d655
l_c0d3:
        ret

        .org    0xc0d4
f_c0d4:
        mov     dptr,#0x04f6
        movx    a,@dptr
        mov     r7,a
        clr     a
        mov     r5,a

        .org    0xc0db
f_c0db:
        mov     dptr,#0x0500
        mov     a,r5
        movx    @dptr,a
        mov     dptr,#0x04ff
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#board_type
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r6,a
        mov     dptr,#tx_route
        movx    a,@dptr
        add     a,r6
        mov     dptr,#t_e642
        movc    a,@a+dptr
        cjne    a,ar7,l_c103
        mov     dptr,#0x0500
        movx    a,@dptr
        mov     r5,a
        clr     a
        mov     r7,a
        lcall   f_d678
l_c103:
        mov     dptr,#board_type
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r7,a
        mov     dptr,#tx_route
        movx    a,@dptr
        add     a,r7
        mov     dptr,#t_e662
        movc    a,@a+dptr
        mov     r7,a
        mov     dptr,#0x04ff
        movx    a,@dptr
        cjne    a,ar7,l_c124
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        mov     r7,#0x01
        lcall   f_d678
l_c124:
        ret

; このポートを映す出力を開始する。
        .org    0xc125
rx_start_outputs:
        mov     dptr,#0x04ec
        mov     a,r7
        movx    @dptr,a
        clr     a
        inc     dptr
        movx    @dptr,a
l_c12d:
        mov     dptr,#0x04ed
        movx    a,@dptr
        mov     r7,a
        clr     c
        subb    a,#0x02
        jnc     l_c170
        mov     a,#<tx_source
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#>tx_source
        mov     dph,a
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x04ec
        movx    a,@dptr
        mov     r6,a
        mov     a,r7
        cjne    a,ar6,l_c168
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        lcall   tx_stop
        mov     dptr,#0x04ed
        movx    a,@dptr
        mov     r7,a
        add     a,#<tx_state
        mov     dpl,a
        clr     a
        addc    a,#>tx_state
        mov     dph,a
        mov     a,#0x03
        movx    @dptr,a
        mov     r5,#0x01
        lcall   tx_start
l_c168:
        mov     dptr,#0x04ed
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        sjmp    l_c12d
l_c170:
        ret

        .org    0xc171
f_c171:
        mov     a,r7
        dec     a
        jz      l_c199
        inc     a
        jnz     l_c1bc
        mov     dptr,#0xf216
        movx    a,@dptr
        orl     a,#0x30
        movx    @dptr,a
        mov     dptr,#0xf220
        movx    a,@dptr
        orl     a,#0x02
        movx    @dptr,a
        mov     r7,#0x0a
        mov     r6,#0x00
        lcall   delay_us
        mov     dptr,#0xf216
        movx    a,@dptr
        anl     a,#0xcf
        movx    @dptr,a
        mov     dptr,#0xf220
        sjmp    l_c1b8
l_c199:
        mov     dptr,#0xf316
        movx    a,@dptr
        orl     a,#0x30
        movx    @dptr,a
        mov     dptr,#0xf320
        movx    a,@dptr
        orl     a,#0x02
        movx    @dptr,a
        mov     r7,#0x0a
        mov     r6,#0x00
        lcall   delay_us
        mov     dptr,#0xf316
        movx    a,@dptr
        anl     a,#0xcf
        movx    @dptr,a
        mov     dptr,#0xf320
l_c1b8:
        movx    a,@dptr
        anl     a,#0xfd
        movx    @dptr,a
l_c1bc:
        ret

        .org    0xc1bd
f_c1bd:
        mov     a,#<tx_source
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#>tx_source
        mov     dph,a
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x04f3
        movx    @dptr,a
        mov     dptr,#board_type
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r6,a
        mov     dptr,#tx_route
        movx    a,@dptr
        add     a,r6
        mov     dptr,#t_e682
        movc    a,@a+dptr
        mov     r6,a
        mov     a,r7
        cjne    a,ar6,l_c1e8
        clr     a
        mov     r7,a
        lcall   f_d47e
l_c1e8:
        mov     dptr,#board_type
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r7,a
        mov     dptr,#tx_route
        movx    a,@dptr
        add     a,r7
        mov     dptr,#t_e6a2
        movc    a,@a+dptr
        mov     r7,a
        mov     dptr,#0x04f3
        movx    a,@dptr
        cjne    a,ar7,l_c206
        mov     r7,#0x01
        lcall   f_d47e
l_c206:
        ret

        .org    0xc207
f_c207:
        mov     dptr,#0x0500
        mov     a,r5
        movx    @dptr,a
        mov     dptr,#0x04ff
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#board_type
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r6,a
        mov     dptr,#tx_route
        movx    a,@dptr
        add     a,r6
        mov     dptr,#t_e642
        movc    a,@a+dptr
        cjne    a,ar7,l_c22f
        mov     dptr,#0x0500
        movx    a,@dptr
        mov     r5,a
        clr     a
        mov     r7,a
        lcall   f_c557
l_c22f:
        mov     dptr,#board_type
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r7,a
        mov     dptr,#tx_route
        movx    a,@dptr
        add     a,r7
        mov     dptr,#t_e662
        movc    a,@a+dptr
        mov     r7,a
        mov     dptr,#0x04ff
        movx    a,@dptr
        cjne    a,ar7,l_c250
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        mov     r7,#0x01
        lcall   f_c557
l_c250:
        ret

        .org    0xc251
f_c251:
        mov     dptr,#0x0500
        mov     a,r5
        movx    @dptr,a
        mov     dptr,#0x04ff
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#board_type
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r6,a
        mov     dptr,#tx_route
        movx    a,@dptr
        add     a,r6
        mov     dptr,#t_e642
        movc    a,@a+dptr
        cjne    a,ar7,l_c279
        mov     dptr,#0x0500
        movx    a,@dptr
        mov     r5,a
        clr     a
        mov     r7,a
        lcall   f_dd5f
l_c279:
        mov     dptr,#board_type
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r7,a
        mov     dptr,#tx_route
        movx    a,@dptr
        add     a,r7
        mov     dptr,#t_e662
        movc    a,@a+dptr
        mov     r7,a
        mov     dptr,#0x04ff
        movx    a,@dptr
        cjne    a,ar7,l_c29a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        mov     r7,#0x01
        lcall   f_dd5f
l_c29a:
        ret

        .org    0xc29b
f_c29b:
        mov     dptr,#0x056e
        movx    a,@dptr
        mov     r7,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        xch     a,r7
        mov     dptr,#0x0721
        movx    @dptr,a
        inc     dptr
        mov     a,r6
        movx    @dptr,a
        inc     dptr
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0x0571
        movx    a,@dptr
        xch     a,r3
        movx    @dptr,a
        inc     dptr
        movx    a,@dptr
        xch     a,r2
        movx    @dptr,a
        inc     dptr
        movx    a,@dptr
        xch     a,r1
        movx    @dptr,a
        mov     r7,#0x22
        mov     dptr,#0x0724
l_c2c3:
        mov     r5,dpl
        mov     r4,dph
        lcall   c51_cldptr
        mov     dpl,r5
        mov     dph,r4
        movx    @dptr,a
        inc     dptr
        inc     r1
        mov     a,r1
        jnz     l_c2d5
        inc     r2
l_c2d5:
        djnz    r7,l_c2c3
        mov     dptr,#0x0571
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a
        ljmp    l_1ad6

        .org    0xc2e5
f_c2e5:
        mov     dptr,#0x04ff
        mov     a,r7
        movx    @dptr,a
        lcall   f_ca03
        mov     dptr,#board_type
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r7,a
        mov     dptr,#tx_route
        movx    a,@dptr
        add     a,r7
        mov     dptr,#t_e642
        movc    a,@a+dptr
        mov     r6,a
        mov     dptr,#0x04ff
        movx    a,@dptr
        mov     r7,a
        cjne    a,ar6,l_c30c
        clr     a
        mov     r5,a
        lcall   f_8ec2
l_c30c:
        mov     dptr,#board_type
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r7,a
        mov     dptr,#tx_route
        movx    a,@dptr
        add     a,r7
        mov     dptr,#t_e662
        movc    a,@a+dptr
        mov     r6,a
        mov     dptr,#0x04ff
        movx    a,@dptr
        mov     r7,a
        cjne    a,ar6,l_c32b
        mov     r5,#0x01
        lcall   f_8ec2
l_c32b:
        ret

        .org    0xc32c
f_c32c:
        mov     r2,#0x00
        mov     r1,#0x01

        .org    0xc330
f_c330:
        mov     r3,#0x01
        clr     a
        mov     r7,a

        .org    0xc334
f_c334:
        mov     dptr,#0x050d
        mov     a,r7
        movx    @dptr,a
        inc     dptr
        mov     a,r3
        movx    @dptr,a
        inc     dptr
        mov     a,r2
        movx    @dptr,a
        inc     dptr
        mov     a,r1
        movx    @dptr,a
        lcall   f_ca3d
        mov     dptr,#0x050d
        movx    a,@dptr
        mov     r7,a
        inc     dptr
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        add     a,#0x80
        mov     r1,a
        clr     a
        addc    a,r2
        mov     r2,a
        lcall   f_ca75
        mov     dptr,#0x050d
        movx    a,@dptr
        mov     r7,a
        inc     dptr
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        add     a,#0x00
        mov     r1,a
        mov     a,r2
        addc    a,#0x01
        mov     r2,a
        ljmp    l_caad

        .org    0xc372
f_c372:
        mov     dptr,#0x0b00
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        movx    a,@dptr
        anl     a,#0x03
        mov     r7,a
        movx    @dptr,a
        mov     dptr,#tx_source
        movx    a,@dptr
        xrl     a,r7
        jz      l_c3b7
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        mov     dptr,#0x0b00
        movx    a,@dptr
        mov     r7,a
        xrl     a,r6
        jz      l_c3b7
        mov     a,#<rx_state
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#>rx_state
        mov     dph,a
        movx    a,@dptr
        xrl     a,#0x02
        jnz     l_c3b7
        mov     r5,a
        lcall   rx_hpd_low
        mov     a,r7
        jz      l_c3b7
        mov     dptr,#0x0b00
        movx    a,@dptr
        mov     r7,a
        add     a,#0xc7
        lcall   f_000e
        mov     dptr,#0x0b00
        movx    a,@dptr
        mov     r7,a
        lcall   rx_stop_outputs
l_c3b7:
        ret

        .org    0xc3b8
f_c3b8:
        jnb     scon.0,l_c3fd
        mov     dptr,#0x04a0
        movx    a,@dptr
        jnz     l_c3fb
        mov     dptr,#0x049f
        movx    a,@dptr
        add     a,#0x01
        mov     r7,a
        clr     a
        rlc     a
        mov     r6,a
        clr     c
        mov     a,r7
        subb    a,#0x1e
        mov     a,r6
        xrl     a,#0x80
        subb    a,#0x80
        jnc     l_c3fb
        movx    a,@dptr
        mov     r7,a
        inc     a
        movx    @dptr,a
        mov     a,#0x81
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#0x04
        mov     dph,a
        mov     a,sbuf
        movx    @dptr,a
        mov     dptr,#tick
        movx    a,@dptr
        mov     r4,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        inc     dptr
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x04e6
        lcall   c51_lstxdata
l_c3fb:
        clr     scon.0
l_c3fd:
        ret

        .org    0xc3fe
f_c3fe:
        mov     dptr,#0x04fd
        mov     a,r7
        movx    @dptr,a
        clr     a
        mov     r7,a
        mov     r6,a
l_c406:
        mov     a,#<tx_source
        add     a,r6
        mov     dpl,a
        clr     a
        addc    a,#>tx_source
        mov     dph,a
        movx    a,@dptr
        mov     r5,a
        mov     dptr,#0x04fd
        movx    a,@dptr
        mov     r4,a
        mov     a,r5
        cjne    a,ar4,l_c41c
        inc     r7
l_c41c:
        inc     r6
        mov     a,r6
        cjne    a,#0x02,l_c406
        mov     a,r7
        cjne    a,#0x02,l_c427
        sjmp    l_c43d
l_c427:
        mov     dptr,#0x04df
        movx    a,@dptr
        add     a,#<tx_source
        mov     dpl,a
        clr     a
        addc    a,#>tx_source
        mov     dph,a
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x04fd
        movx    a,@dptr
        cjne    a,ar7,l_c442
l_c43d:
        clr     a
        mov     r7,a
        lcall   f_cefb
l_c442:
        ret

; 受信PLLがロックしていれば1を返す。信号のクロックがなければロックしない。
        .org    0xc443
rx_pll_locked:
        mov     dptr,#0x04ff
        mov     a,r7
        movx    @dptr,a
        clr     a
        mov     r6,a
        mov     dptr,#board_type
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r5,a
        mov     dptr,#tx_route
        movx    a,@dptr
        add     a,r5
        mov     dptr,#t_e642
        movc    a,@a+dptr
        cjne    a,ar7,l_c465
        clr     a
        mov     r7,a
        lcall   rx_pll_locked_hw
        mov     r6,ar7
l_c465:
        mov     dptr,#board_type
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r7,a
        mov     dptr,#tx_route
        movx    a,@dptr
        add     a,r7
        mov     dptr,#t_e662
        movc    a,@a+dptr
        mov     r7,a
        mov     dptr,#0x04ff
        movx    a,@dptr
        cjne    a,ar7,l_c485
        mov     r7,#0x01
        lcall   rx_pll_locked_hw
        mov     r6,ar7
l_c485:
        mov     r7,ar6
        ret

        .org    0xc488
f_c488:
        mov     dptr,#0x04ff
        mov     a,r7
        movx    @dptr,a
        clr     a
        mov     r6,a
        mov     dptr,#board_type
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r5,a
        mov     dptr,#tx_route
        movx    a,@dptr
        add     a,r5
        mov     dptr,#t_e642
        movc    a,@a+dptr
        cjne    a,ar7,l_c4aa
        clr     a
        mov     r7,a
        lcall   f_bded
        mov     r6,ar7
l_c4aa:
        mov     dptr,#board_type
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r7,a
        mov     dptr,#tx_route
        movx    a,@dptr
        add     a,r7
        mov     dptr,#t_e662
        movc    a,@a+dptr
        mov     r7,a
        mov     dptr,#0x04ff
        movx    a,@dptr
        cjne    a,ar7,l_c4ca
        mov     r7,#0x01
        lcall   f_bded
        mov     r6,ar7
l_c4ca:
        mov     r7,ar6
        ret

        .org    0xc4cd
f_c4cd:
        mov     dptr,#0x04ff
        mov     a,r7
        movx    @dptr,a
        clr     a
        mov     r6,a
        mov     dptr,#board_type
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r5,a
        mov     dptr,#tx_route
        movx    a,@dptr
        add     a,r5
        mov     dptr,#t_e642
        movc    a,@a+dptr
        cjne    a,ar7,l_c4ef
        clr     a
        mov     r7,a
        lcall   f_da86
        mov     r6,ar7
l_c4ef:
        mov     dptr,#board_type
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r7,a
        mov     dptr,#tx_route
        movx    a,@dptr
        add     a,r7
        mov     dptr,#t_e662
        movc    a,@a+dptr
        mov     r7,a
        mov     dptr,#0x04ff
        movx    a,@dptr
        cjne    a,ar7,l_c50f
        mov     r7,#0x01
        lcall   f_da86
        mov     r6,ar7
l_c50f:
        mov     r7,ar6
        ret

        .org    0xc512
f_c512:
        mov     dptr,#0x04f0
        mov     a,r7
        movx    @dptr,a
        clr     a
        mov     r6,a
        mov     dptr,#board_type
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r5,a
        mov     dptr,#tx_route
        movx    a,@dptr
        add     a,r5
        mov     dptr,#t_e642
        movc    a,@a+dptr
        cjne    a,ar7,l_c534
        clr     a
        mov     r7,a
        lcall   f_d109
        mov     r6,ar7
l_c534:
        mov     dptr,#board_type
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r7,a
        mov     dptr,#tx_route
        movx    a,@dptr
        add     a,r7
        mov     dptr,#t_e662
        movc    a,@a+dptr
        mov     r7,a
        mov     dptr,#0x04f0
        movx    a,@dptr
        cjne    a,ar7,l_c554
        mov     r7,#0x01
        lcall   f_d109
        mov     r6,ar7
l_c554:
        mov     r7,ar6
        ret

        .org    0xc557
f_c557:
        mov     a,r7
        dec     a
        jz      l_c57d
        inc     a
        jnz     l_c59b
        mov     a,r5
        setb    c
        subb    a,#0x00
        mov     dptr,#0xe251
        jc      l_c572
        mov     a,#0x04
        movx    @dptr,a
        mov     dptr,#0xe76c
        movx    a,@dptr
        orl     a,#0x01
        movx    @dptr,a
        ret
l_c572:
        mov     a,#0x02
        movx    @dptr,a
        mov     dptr,#0xe76c
        movx    a,@dptr
        anl     a,#0xfe
        movx    @dptr,a
        ret
l_c57d:
        mov     a,r5
        setb    c
        subb    a,#0x00
        mov     dptr,#0xe271
        jc      l_c591
        mov     a,#0x04
        movx    @dptr,a
        mov     dptr,#0xe76c
        movx    a,@dptr
        orl     a,#0x02
        movx    @dptr,a
        ret
l_c591:
        mov     a,#0x02
        movx    @dptr,a
        mov     dptr,#0xe76c
        movx    a,@dptr
        anl     a,#0xfd
        movx    @dptr,a
l_c59b:
        ret

        .org    0xc59c
f_c59c:
        mov     dptr,#0x04c6
        movx    a,@dptr
        xrl     a,#0x01
        jnz     l_c5c3
        mov     dptr,#tx_source
        movx    a,@dptr
        mov     r7,a
        lcall   f_c916
        mov     dptr,#tx_source+1
        movx    a,@dptr
        mov     r7,a
        lcall   f_c952
        mov     dptr,#0x04e1
        movx    a,@dptr
        mov     r7,a
        lcall   f_ce33
        mov     dptr,#0x04df
        movx    a,@dptr
        mov     r7,a
        sjmp    l_c5d4
l_c5c3:
        mov     r7,#0xff
        lcall   f_c916
        mov     r7,#0xff
        lcall   f_c952
        mov     r7,#0xff
        lcall   f_ce33
        mov     r7,#0xff
l_c5d4:
        lcall   f_d434
        mov     dptr,#0x04c6
        movx    a,@dptr
        mov     r7,a
        lcall   f_d55c
        ret

        .org    0xc5e0
f_c5e0:
        mov     dptr,#0x0af7
        movx    a,@dptr
        mov     r6,a
        mov     a,r7
        add     a,acc
        add     a,#<0x0acc
        mov     dpl,a
        clr     a
        addc    a,#>0x0acc
        mov     dph,a
        mov     a,r6
        movx    @dptr,a
        mov     dptr,#0x0af8
        movx    a,@dptr
        mov     r6,a
        mov     a,r7
        add     a,acc
        add     a,#<0x0acd
        mov     dpl,a
        clr     a
        addc    a,#>0x0acd
        mov     dph,a
        mov     a,r6
        movx    @dptr,a
        mov     a,r7
        mov     b,#0x02
        mul     ab
        add     a,#0xcc
        mov     r1,a
        mov     a,#0x0a
        addc    a,b
        mov     r2,a
        mov     r3,#0x01
        mov     dptr,#0x0509
        mov     a,#0x01
        movx    @dptr,a
        clr     a
        mov     r7,a
        lcall   f_63cd
        ljmp    l_d940

; どこからも呼ばれていない
        .org    0xc623
f_c623:
        mov     dptr,#0x0000
        movx    a,@dptr
        mov     r6,a
        mov     dptr,#0x0000
        movx    a,@dptr
        mov     r7,a
        add     a,#<0x0749
        mov     dpl,a
        clr     a
        addc    a,#>0x0749
        mov     dph,a
        mov     a,r6
        movx    @dptr,a
        mov     dptr,#0x0000
        movx    a,@dptr
        mov     r5,a
        mov     dptr,#0x0000
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r1,a

        .org    0xc648
f_c648:
        mov     a,r5
        mov     dpl,a
        mov     dph,#0x00
        push    ar1
        mov     a,#0x4a
        add     a,r7
        mov     r1,a
        clr     a
        addc    a,#0x07
        mov     r0,ar1
        mov     r4,a
        mov     r5,#0x01
        pop     ar1
        mov     r6,#0x00
        mov     r7,dpl
        ljmp    c51_copy

        .org    0xc665
f_c665:
        mov     a,r7
        dec     a
        jz      l_c678
        dec     a
        jz      l_c681
        dec     a
        jz      l_c68f
        add     a,#0x03
        jnz     l_c699
        mov     dptr,#0xe38f
        sjmp    l_c684
l_c678:
        mov     dptr,#0xe38f
        movx    a,@dptr
        anl     a,#0xf0
        orl     a,r5
        movx    @dptr,a
        ret
l_c681:
        mov     dptr,#0xe390
l_c684:
        movx    a,@dptr
        anl     a,#0x0f
        mov     r6,a
        mov     a,r5
        swap    a
        anl     a,#0xf0
        orl     a,r6
        movx    @dptr,a
        ret
l_c68f:
        mov     dptr,#0xe390
        movx    a,@dptr
        anl     a,#0xf0
        orl     a,#0x01
        movx    @dptr,a
        ret
l_c699:
        mov     a,r5
        swap    a
        anl     a,#0xf0
        add     a,r5
        mov     dptr,#0xe38f
        movx    @dptr,a
        mov     dptr,#0xe390
        movx    @dptr,a
        ret

        .org    0xc6a7
f_c6a7:
        mov     dptr,#0xf008
        movx    a,@dptr
        anl     a,#0xfd
        movx    @dptr,a
        mov     a,r7
        jnz     l_c6bc
        movx    a,@dptr
        orl     a,#0x04
        movx    @dptr,a
        mov     dptr,#0xe38c
        mov     a,#0x44
        movx    @dptr,a
        ret
l_c6bc:
        mov     dptr,#0xe102
        movx    a,@dptr
        cjne    a,#0xe1,l_c6d3
        mov     dptr,#0xf091
        movx    a,@dptr
        jnb     acc.5,l_c6d3
        mov     dptr,#0xf002
        movx    a,@dptr
        orl     a,#0x08
        movx    @dptr,a
        sjmp    l_c6da
l_c6d3:
        mov     dptr,#0xf002
        movx    a,@dptr
        anl     a,#0xf7
        movx    @dptr,a
l_c6da:
        mov     dptr,#0xf008
        movx    a,@dptr
        anl     a,#0xfb
        movx    @dptr,a
        mov     dptr,#0xe38c
        mov     a,#0x77
        movx    @dptr,a
        ret

        .org    0xc6e8
f_c6e8:
        mov     a,r7
        dec     a
        jz      l_c70c
        inc     a
        jnz     l_c728
        mov     a,r5
        mov     dptr,#0xe537
        cjne    a,#0x01,l_c704
        movx    a,@dptr
        orl     a,#0x10
        movx    @dptr,a
        anl     a,#0xef
        movx    @dptr,a
        orl     a,#0x20
        movx    @dptr,a
        anl     a,#0xdf
        movx    @dptr,a
        ret
l_c704:
        movx    a,@dptr
        orl     a,#0x10
        movx    @dptr,a
        orl     a,#0x20
        movx    @dptr,a
        ret
l_c70c:
        mov     a,r5
        mov     dptr,#0xe537
        cjne    a,#0x01,l_c721
        movx    a,@dptr
        orl     a,#0x40
        movx    @dptr,a
        anl     a,#0xbf
        movx    @dptr,a
        orl     a,#0x80
        movx    @dptr,a
        anl     a,#0x7f
        movx    @dptr,a
        ret
l_c721:
        movx    a,@dptr
        orl     a,#0x40
        movx    @dptr,a
        orl     a,#0x80
        movx    @dptr,a
l_c728:
        ret

; モニターのHPDがあれば1を返す。引数r7=出力。
        .org    0xc729
tx_has_hpd:
        clr     a
        mov     r6,a
        mov     a,r7
        dec     a
        jz      l_c74d
        inc     a
        jnz     l_c766
        mov     dptr,#0xe5b9
        movx    a,@dptr
        jnb     acc.6,l_c744
        mov     r6,#0x01
        mov     dptr,#0xe084
        movx    a,@dptr
        orl     a,#0x01
        movx    @dptr,a
        sjmp    l_c766
l_c744:
        mov     dptr,#0xe084
        movx    a,@dptr
        anl     a,#0xfe
        movx    @dptr,a
        sjmp    l_c766
l_c74d:
        mov     dptr,#0xe5b9
        movx    a,@dptr
        jnb     acc.2,l_c75f
        mov     r6,#0x01
        mov     dptr,#0xe084
        movx    a,@dptr
        orl     a,#0x02
        movx    @dptr,a
        sjmp    l_c766
l_c75f:
        mov     dptr,#0xe084
        movx    a,@dptr
        anl     a,#0xfd
        movx    @dptr,a
l_c766:
        mov     r7,ar6
        ret

        .org    0xc769
f_c769:
        mov     a,r7
        dec     a
        jz      l_c786
        inc     a
        jnz     l_c7a7
        mov     a,r5
        mov     dptr,#0xf252
        jz      l_c77e
        mov     a,#0x08
        movx    @dptr,a
        mov     dptr,#0xf200
        sjmp    l_c792
l_c77e:
        mov     a,#0x0c
        movx    @dptr,a
        mov     dptr,#0xf200
        sjmp    l_c7a0
l_c786:
        mov     a,r5
        mov     dptr,#0xf352
        jz      l_c79a
        mov     a,#0x08
        movx    @dptr,a
        mov     dptr,#0xf300
l_c792:
        movx    a,@dptr
        orl     a,#0x80
        movx    @dptr,a
        orl     a,#0x40
        movx    @dptr,a
        ret
l_c79a:
        mov     a,#0x0c
        movx    @dptr,a
        mov     dptr,#0xf300
l_c7a0:
        movx    a,@dptr
        anl     a,#0x7f
        movx    @dptr,a
        anl     a,#0xbf
        movx    @dptr,a
l_c7a7:
        ret

        .org    0xc7a8
f_c7a8:
        mov     dptr,#0x04ff
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#board_type
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r6,a
        mov     dptr,#tx_route
        movx    a,@dptr
        add     a,r6
        mov     dptr,#t_e682
        movc    a,@a+dptr
        cjne    a,ar7,l_c7c6
        clr     a
        mov     r7,a
        lcall   f_d245
l_c7c6:
        mov     dptr,#board_type
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r7,a
        mov     dptr,#tx_route
        movx    a,@dptr
        add     a,r7
        mov     dptr,#t_e6a2
        movc    a,@a+dptr
        mov     r7,a
        mov     dptr,#0x04ff
        movx    a,@dptr
        cjne    a,ar7,l_c7e4
        mov     r7,#0x01
        lcall   f_d245
l_c7e4:
        ret

        .org    0xc7e5
f_c7e5:
        mov     dptr,#0x04ff
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#board_type
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r6,a
        mov     dptr,#tx_route
        movx    a,@dptr
        add     a,r6
        mov     dptr,#t_e682
        movc    a,@a+dptr
        cjne    a,ar7,l_c803
        clr     a
        mov     r7,a
        lcall   f_c171
l_c803:
        mov     dptr,#board_type
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r7,a
        mov     dptr,#tx_route
        movx    a,@dptr
        add     a,r7
        mov     dptr,#t_e6a2
        movc    a,@a+dptr
        mov     r7,a
        mov     dptr,#0x04ff
        movx    a,@dptr
        cjne    a,ar7,l_c821
        mov     r7,#0x01
        lcall   f_c171
l_c821:
        ret

; 受信PLLを初期化してやり直す。
        .org    0xc822
rx_pll_reset:
        mov     dptr,#0x04ff
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#board_type
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r6,a
        mov     dptr,#tx_route
        movx    a,@dptr
        add     a,r6
        mov     dptr,#t_e642
        movc    a,@a+dptr
        cjne    a,ar7,l_c840
        clr     a
        mov     r7,a
        lcall   rx_pll_reset_hw
l_c840:
        mov     dptr,#board_type
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r7,a
        mov     dptr,#tx_route
        movx    a,@dptr
        add     a,r7
        mov     dptr,#t_e662
        movc    a,@a+dptr
        mov     r7,a
        mov     dptr,#0x04ff
        movx    a,@dptr
        cjne    a,ar7,l_c85e
        mov     r7,#0x01
        lcall   rx_pll_reset_hw
l_c85e:
        ret

        .org    0xc85f
f_c85f:
        mov     dptr,#0x04ff
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#board_type
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r6,a
        mov     dptr,#tx_route
        movx    a,@dptr
        add     a,r6
        mov     dptr,#t_e642
        movc    a,@a+dptr
        cjne    a,ar7,l_c87d
        clr     a
        mov     r7,a
        lcall   f_a6bf
l_c87d:
        mov     dptr,#board_type
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r7,a
        mov     dptr,#tx_route
        movx    a,@dptr
        add     a,r7
        mov     dptr,#t_e662
        movc    a,@a+dptr
        mov     r7,a
        mov     dptr,#0x04ff
        movx    a,@dptr
        cjne    a,ar7,l_c89b
        mov     r7,#0x01
        lcall   f_a6bf
l_c89b:
        ret

        .org    0xc89c
cec_print_addr:
        mov     dptr,#0x0504
        mov     a,r7
        movx    @dptr,a
        lcall   f_a480
        mov     dptr,#0x0504
        movx    a,@dptr
        mov     r7,a
        mov     r3,#0x01
        mov     r2,#0x0a
        mov     r1,#0xf7
        clr     a
        mov     dptr,#0x0509
        movx    @dptr,a
        lcall   f_63cd
        mov     r3,#0xff
        mov     r2,#>s_4607
        mov     r1,#<s_4607             ; "CEC_PhyAddr[0]=%bx"
        mov     dptr,#0x0af7
        movx    a,@dptr
        mov     dptr,#0x0721
        movx    @dptr,a
        lcall   printf
        mov     r3,#0xff
        mov     r2,#>s_461c
        mov     r1,#<s_461c             ; "CEC_PhyAddr[1]=%bx"
        mov     dptr,#0x0af8
        movx    a,@dptr
        mov     dptr,#0x0721
        movx    @dptr,a
        ljmp    printf

        .org    0xc8d9
tx_print_change:
        clr     a
        mov     dptr,#0x04fa
        movx    @dptr,a
        mov     a,r7
        dec     a
        jz      l_c8fa
        inc     a
        jnz     l_c910
        mov     dptr,#0xe54a
        movx    a,@dptr
        jnb     acc.1,l_c910
        mov     dptr,#0x04fa
        mov     a,#0x01
        movx    @dptr,a
        mov     r3,#0xff
        mov     r2,#>s_5192
        mov     r1,#<s_5192             ; "TX0 video change"
        sjmp    l_c90d
l_c8fa:
        mov     dptr,#0xe54a
        movx    a,@dptr
        jnb     acc.3,l_c910
        mov     dptr,#0x04fa
        mov     a,#0x01
        movx    @dptr,a
        mov     r3,#0xff
        mov     r2,#>s_51a5
        mov     r1,#<s_51a5             ; "TX1 video change"
l_c90d:
        lcall   printf
l_c910:
        mov     dptr,#0x04fa
        movx    a,@dptr
        mov     r7,a
        ret

        .org    0xc916
f_c916:
        mov     dptr,#0x04eb
        mov     a,r7
        movx    @dptr,a
        mov     r5,#0x01
        mov     r7,#0xff
        lcall   f_ba32
        mov     r5,#0x01
        mov     r7,#0xff
        lcall   f_ba32
        mov     r5,#0x01
        mov     r7,#0xff
        lcall   f_ba32
        mov     r5,#0x01
        mov     r7,#0xff
        lcall   f_ba32
        mov     dptr,#0x04eb
        movx    a,@dptr
        dec     a
        jz      l_c94a
        dec     a
        jz      l_c94a
        dec     a
        jz      l_c94a
        add     a,#0x03
        jnz     l_c951
        sjmp    l_c94a
l_c94a:
        clr     a
        mov     r5,a
        mov     r7,#0xff
        lcall   f_ba32
l_c951:
        ret

        .org    0xc952
f_c952:
        mov     dptr,#0x04eb
        mov     a,r7
        movx    @dptr,a
        mov     r5,#0x01
        mov     r7,#0xff
        lcall   f_ba32
        mov     r5,#0x01
        mov     r7,#0xff
        lcall   f_ba32
        mov     r5,#0x01
        mov     r7,#0xff
        lcall   f_ba32
        mov     r5,#0x01
        mov     r7,#0xff
        lcall   f_ba32
        mov     dptr,#0x04eb
        movx    a,@dptr
        dec     a
        jz      l_c986
        dec     a
        jz      l_c986
        dec     a
        jz      l_c986
        add     a,#0x03
        jnz     l_c98d
        sjmp    l_c986
l_c986:
        clr     a
        mov     r5,a
        mov     r7,#0xff
        lcall   f_ba32
l_c98d:
        ret

        .org    0xc98e
f_c98e:
        mov     a,r7
        dec     a
        jz      l_c99b
        dec     a
        jz      l_c999
        add     a,#0x02
        jnz     l_c9c8
l_c999:
        sjmp    l_c9b5
l_c99b:
        mov     dptr,#0xe120
        movx    a,@dptr
        anl     a,#0xcf
        movx    @dptr,a
        mov     dptr,#0xf001
        mov     a,#0xf0
        movx    @dptr,a
        mov     dptr,#0xea02
        mov     a,#0x30
        movx    @dptr,a
        mov     dptr,#0xeb0b
        mov     a,#0x6f
        sjmp    l_c9c3
l_c9b5:
        clr     a
        mov     dptr,#0xf001
        movx    @dptr,a
        mov     dptr,#0xea02
        movx    @dptr,a
        mov     dptr,#0xeb0b
        mov     a,#0x2f
l_c9c3:
        movx    @dptr,a
        mov     dptr,#0xee0b
        movx    @dptr,a
l_c9c8:
        ret

        .org    0xc9c9
s_c9c9:
        .db     0x0d,0x0a
        .ascii  "HD-DV:%bx,%bx"
        .db     0x00
s_c9d9:
        .db     0x0d,0x0a
        .ascii  "BlockNum=%bx %bx %bx"
        .db     0x00
s_c9f0:
        .db     0x0d,0x0a
        .ascii  "EDID=%.2bx,%.2bx"
        .db     0x00

        .org    0xca03
f_ca03:
        mov     a,r7
        dec     a
        jz      l_ca1c
        dec     a
        jz      l_ca27
        dec     a
        jz      l_ca32
        add     a,#0x03
        jnz     l_ca3c
        mov     dptr,#0xe20d
        movx    a,@dptr
        anl     a,#0x8f
        movx    @dptr,a
        orl     a,#0x40
        movx    @dptr,a
        ret
l_ca1c:
        mov     dptr,#0xe20d
        movx    a,@dptr
        anl     a,#0xf8
        movx    @dptr,a
        orl     a,#0x04
        movx    @dptr,a
        ret
l_ca27:
        mov     dptr,#0xe20e
        movx    a,@dptr
        anl     a,#0x8f
        movx    @dptr,a
        orl     a,#0x10
        movx    @dptr,a
        ret
l_ca32:
        mov     dptr,#0xe20e
        movx    a,@dptr
        anl     a,#0xf8
        movx    @dptr,a
        orl     a,#0x01
        movx    @dptr,a
l_ca3c:
        ret

        .org    0xca3d
f_ca3d:
        mov     dptr,#0x0511
        mov     a,r3
        movx    @dptr,a
        inc     dptr
        mov     a,r2
        movx    @dptr,a
        inc     dptr
        mov     a,r1
        movx    @dptr,a
        mov     a,r7
        mov     b,#0x80
        mul     ab
        add     a,#0xaa
        mov     r1,a
        mov     a,#0x08
        addc    a,b
        mov     r2,a
        mov     r3,#0x01
        push    ar3
        push    ar2
        mov     dptr,#0x0511
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r0,a
        mov     r4,ar2
        mov     r5,ar3
        pop     ar2
        pop     ar3
        mov     r6,#0x00
        mov     r7,#0x80
        ljmp    c51_copy

        .org    0xca75
f_ca75:
        mov     dptr,#0x0511
        mov     a,r3
        movx    @dptr,a
        inc     dptr
        mov     a,r2
        movx    @dptr,a
        inc     dptr
        mov     a,r1
        movx    @dptr,a
        mov     a,r7
        mov     b,#0x80
        mul     ab
        add     a,#0x4a
        mov     r1,a
        mov     a,#0x07
        addc    a,b
        mov     r2,a
        mov     r3,#0x01
        push    ar3
        push    ar2
        mov     dptr,#0x0511
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r0,a
        mov     r4,ar2
        mov     r5,ar3
        pop     ar2
        pop     ar3
        mov     r6,#0x00
        mov     r7,#0x80
        ljmp    c51_copy
l_caad:
        mov     dptr,#0x0511
        mov     a,r3
        movx    @dptr,a
        inc     dptr
        mov     a,r2
        movx    @dptr,a
        inc     dptr
        mov     a,r1
        movx    @dptr,a
        mov     a,r7
        mov     b,#0x80
        mul     ab
        add     a,#0xaa
        mov     r1,a
        mov     a,#0x09
        addc    a,b
        mov     r2,a
        mov     r3,#0x01
        push    ar3
        push    ar2
        mov     dptr,#0x0511
        movx    a,@dptr
        mov     r3,a
        inc     dptr
        movx    a,@dptr
        mov     r2,a
        inc     dptr
        movx    a,@dptr
        mov     r0,a
        mov     r4,ar2
        mov     r5,ar3
        pop     ar2
        pop     ar3
        mov     r6,#0x00
        mov     r7,#0x80
        ljmp    c51_copy

        .org    0xcae5
f_cae5:
        mov     dptr,#0x0001
        lcall   c51_cldoptr
        mov     r7,a
        lcall   c51_cldptr
        mov     r6,a
        clr     c
        subb    a,r7
        mov     dptr,#0x0002
        jnc     l_cafa
        mov     a,r6
        sjmp    l_cafb
l_cafa:
        mov     a,r7
l_cafb:
        lcall   c51_cstoptr
        mov     dptr,#0x0002
        lcall   c51_cldoptr
        clr     c
        subb    a,#0x02
        mov     dptr,#0x0002
        jc      l_cb10
        mov     a,#0x02
        sjmp    l_cb12
l_cb10:
        mov     a,#0x01
l_cb12:
        lcall   c51_cstoptr
        mov     dptr,#0x0002
        lcall   c51_cldoptr
        mov     r7,a
        ret

        .org    0xcb1d
f_cb1d:
        mov     a,r7
        xrl     a,#0x02
        jnz     l_cb53
        mov     r3,#0x01
        mov     r2,#0x0b
        mov     r1,#0xef
        mov     r5,#0x40
        mov     r4,#0x1f
        lcall   elapsed
        mov     a,r7
        jz      l_cb53
        mov     dptr,#0x04e2
        movx    a,@dptr
        cjne    a,#0x88,l_cb43
        inc     dptr
        movx    a,@dptr
        cjne    a,#0x88,l_cb43
        mov     r7,#0x01
        ljmp    f_cefb
l_cb43:
        mov     dptr,#0x04e2
        movx    a,@dptr
        mov     r7,a
        lcall   f_c6a7
        mov     dptr,#0x04e3
        movx    a,@dptr
        mov     r7,a
        lcall   f_ddfd
l_cb53:
        ret

; このポートを映している出力を止める。
        .org    0xcb54
rx_stop_outputs:
        mov     dptr,#0x04fd
        mov     a,r7
        movx    @dptr,a
        clr     a
        inc     dptr
        movx    @dptr,a
        movx    @dptr,a
l_cb5d:
        mov     dptr,#0x04fe
        movx    a,@dptr
        mov     r7,a
        clr     c
        subb    a,#0x02
        jnc     l_cb8a
        mov     a,#<tx_source
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#>tx_source
        mov     dph,a
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x04fd
        movx    a,@dptr
        mov     r6,a
        mov     a,r7
        cjne    a,ar6,l_cb82
        inc     dptr
        movx    a,@dptr
        mov     r7,a
        lcall   tx_stop
l_cb82:
        mov     dptr,#0x04fe
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        sjmp    l_cb5d
l_cb8a:
        ret

        .org    0xcb8b
f_cb8b:
        mov     a,r7
        clr     c
        subb    a,#0x14
        jnc     l_cbb4
        mov     a,r7
        clr     c
        rrc     a
        add     a,#0x76
        mov     r3,a
        clr     a
        addc    a,#0xe5
        mov     dpl,r3
        mov     dph,a
        mov     a,r7
        jb      acc.0,l_cbac
        mov     a,r5
        swap    a
        anl     a,#0xf0
        mov     r5,a
        movx    a,@dptr
        anl     a,#0x0f
        sjmp    l_cbaf
l_cbac:
        movx    a,@dptr
        anl     a,#0xf0
l_cbaf:
        movx    @dptr,a
        movx    a,@dptr
        orl     a,r5
        movx    @dptr,a
        ret
l_cbb4:
        mov     a,r7
        cjne    a,#0x2b,l_cbc1
        mov     dptr,#0xe575
        movx    a,@dptr
        anl     a,#0xf0
        movx    @dptr,a
        orl     a,r5
        movx    @dptr,a
l_cbc1:
        ret

        .org    0xcbc2
f_cbc2:
        mov     r5,#0x09
        mov     r7,#0x04
        lcall   f_c665
        clr     a
        mov     dptr,#0xe5bc
        movx    @dptr,a
        mov     dptr,#0xe5ef
        movx    a,@dptr
        anl     a,#0xbf
        movx    @dptr,a
        anl     a,#0xfb
        movx    @dptr,a
        mov     dptr,#0xe777
        mov     a,#0x64
        movx    @dptr,a
        mov     dptr,#0xe779
        mov     a,#0x32
        movx    @dptr,a
        mov     dptr,#0xf610
        mov     a,#0x7c
        movx    @dptr,a
        mov     dptr,#0xe360
        mov     a,#0x63
        movx    @dptr,a
        mov     dptr,#0xf611
        mov     a,#0xc0
        movx    @dptr,a
        ret

        .org    0xcbf7
f_cbf7:
        mov     dptr,#0x050b
        mov     a,r5
        movx    @dptr,a
        mov     dptr,#0x08be
        movx    a,@dptr
        orl     a,#0x80
        movx    @dptr,a
        mov     r6,#0x00
        mov     r3,#0x07
        mov     r2,#0x00
        clr     a
        mov     r5,a
        mov     r4,a
        lcall   f_aeaf
        mov     dptr,#0x050c
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0x050b
        movx    a,@dptr
        mov     r7,a
        mov     r6,#0x00
        mov     r3,#0x0f
        mov     r2,#0x00
        clr     a
        mov     r5,a
        mov     r4,a
        lcall   f_aeaf
        mov     dptr,#0x050d
        mov     a,r7
        movx    @dptr,a
        ret

        .org    0xcc2b
f_cc2b:
        mov     dptr,#0x04eb
        mov     a,#0x84
        movx    @dptr,a
        mov     dptr,#0x0af7
        movx    a,@dptr
        mov     dptr,#0x04ec
        movx    @dptr,a
        mov     dptr,#0x0af8
        movx    a,@dptr
        mov     dptr,#0x04ed
        movx    @dptr,a
        mov     dptr,#0x0ab8
        movx    a,@dptr
        mov     dptr,#0x04ee
        movx    @dptr,a
        mov     dptr,#0x0ab7
        movx    a,@dptr
        orl     a,#0x0f
        mov     r7,a
        mov     r3,#0x01
        mov     r2,#0x04
        mov     r1,#0xeb
        mov     dptr,#0x04f3
        mov     a,#0x04
        movx    @dptr,a
        ljmp    cec_send

        .org    0xcc5f
f_cc5f:
        mov     a,r7
        dec     a
        jz      l_cc75
        dec     a
        jz      l_cc7d
        dec     a
        jz      l_cc88
        add     a,#0x03
        jnz     l_cc92
        mov     dptr,#0xe20f
        movx    a,@dptr
        anl     a,#0x7f
        sjmp    l_cc83
l_cc75:
        mov     dptr,#0xe20f
        movx    a,@dptr
        anl     a,#0x7f
        sjmp    l_cc8e
l_cc7d:
        mov     dptr,#0xe20f
        movx    a,@dptr
        orl     a,#0x80
l_cc83:
        movx    @dptr,a
        anl     a,#0xbf
        movx    @dptr,a
        ret
l_cc88:
        mov     dptr,#0xe20f
        movx    a,@dptr
        orl     a,#0x80
l_cc8e:
        movx    @dptr,a
        orl     a,#0x40
        movx    @dptr,a
l_cc92:
        ret

        .org    0xcc93
f_cc93:
        mov     a,r7
        dec     a
        jz      l_cca9
        dec     a
        jz      l_ccb1
        dec     a
        jz      l_ccbc
        add     a,#0x03
        jnz     l_ccc6
        mov     dptr,#0xe20f
        movx    a,@dptr
        anl     a,#0xdf
        sjmp    l_ccb7
l_cca9:
        mov     dptr,#0xe20f
        movx    a,@dptr
        anl     a,#0xdf
        sjmp    l_ccc2
l_ccb1:
        mov     dptr,#0xe20f
        movx    a,@dptr
        orl     a,#0x20
l_ccb7:
        movx    @dptr,a
        anl     a,#0xef
        movx    @dptr,a
        ret
l_ccbc:
        mov     dptr,#0xe20f
        movx    a,@dptr
        orl     a,#0x20
l_ccc2:
        movx    @dptr,a
        orl     a,#0x10
        movx    @dptr,a
l_ccc6:
        ret

        .org    0xccc7
f_ccc7:
        mov     a,r7
        dec     a
        jz      l_ccdd
        dec     a
        jz      l_cce5
        dec     a
        jz      l_ccf0
        add     a,#0x03
        jnz     l_ccfa
        mov     dptr,#0xe760
        movx    a,@dptr
        anl     a,#0xdf
        sjmp    l_cceb
l_ccdd:
        mov     dptr,#0xe760
        movx    a,@dptr
        anl     a,#0xdf
        sjmp    l_ccf6
l_cce5:
        mov     dptr,#0xe760
        movx    a,@dptr
        orl     a,#0x20
l_cceb:
        movx    @dptr,a
        anl     a,#0xef
        movx    @dptr,a
        ret
l_ccf0:
        mov     dptr,#0xe760
        movx    a,@dptr
        orl     a,#0x20
l_ccf6:
        movx    @dptr,a
        orl     a,#0x10
        movx    @dptr,a
l_ccfa:
        ret

        .org    0xccfb
f_ccfb:
        mov     a,r7
        dec     a
        jz      l_cd11
        dec     a
        jz      l_cd19
        dec     a
        jz      l_cd24
        add     a,#0x03
        jnz     l_cd2e
        mov     dptr,#0xe760
        movx    a,@dptr
        anl     a,#0x7f
        sjmp    l_cd1f
l_cd11:
        mov     dptr,#0xe760
        movx    a,@dptr
        anl     a,#0x7f
        sjmp    l_cd2a
l_cd19:
        mov     dptr,#0xe760
        movx    a,@dptr
        orl     a,#0x80
l_cd1f:
        movx    @dptr,a
        anl     a,#0xbf
        movx    @dptr,a
        ret
l_cd24:
        mov     dptr,#0xe760
        movx    a,@dptr
        orl     a,#0x80
l_cd2a:
        movx    @dptr,a
        orl     a,#0x40
        movx    @dptr,a
l_cd2e:
        ret

        .org    0xcd2f
f_cd2f:
        mov     a,r7
        dec     a
        jz      l_cd45
        dec     a
        jz      l_cd4d
        dec     a
        jz      l_cd58
        add     a,#0x03
        jnz     l_cd62
        mov     dptr,#0xf000
        movx    a,@dptr
        anl     a,#0xf7
        sjmp    l_cd53
l_cd45:
        mov     dptr,#0xf000
        movx    a,@dptr
        anl     a,#0xf7
        sjmp    l_cd5e
l_cd4d:
        mov     dptr,#0xf000
        movx    a,@dptr
        orl     a,#0x08
l_cd53:
        movx    @dptr,a
        anl     a,#0xfb
        movx    @dptr,a
        ret
l_cd58:
        mov     dptr,#0xf000
        movx    a,@dptr
        orl     a,#0x08
l_cd5e:
        movx    @dptr,a
        orl     a,#0x04
        movx    @dptr,a
l_cd62:
        ret

        .org    0xcd63
f_cd63:
        mov     a,r7
        dec     a
        jz      l_cd79
        dec     a
        jz      l_cd81
        dec     a
        jz      l_cd8c
        add     a,#0x03
        jnz     l_cd96
        mov     dptr,#0xf000
        movx    a,@dptr
        anl     a,#0xfd
        sjmp    l_cd87
l_cd79:
        mov     dptr,#0xf000
        movx    a,@dptr
        anl     a,#0xfd
        sjmp    l_cd92
l_cd81:
        mov     dptr,#0xf000
        movx    a,@dptr
        orl     a,#0x02
l_cd87:
        movx    @dptr,a
        anl     a,#0xfe
        movx    @dptr,a
        ret
l_cd8c:
        mov     dptr,#0xf000
        movx    a,@dptr
        orl     a,#0x02
l_cd92:
        movx    @dptr,a
        orl     a,#0x01
        movx    @dptr,a
l_cd96:
        ret

        .org    0xcd97
f_cd97:
        mov     a,r7
        dec     a
        jz      l_cdad
        dec     a
        jz      l_cdb5
        dec     a
        jz      l_cdc0
        add     a,#0x03
        jnz     l_cdca
        mov     dptr,#0xe7a8
        movx    a,@dptr
        anl     a,#0xdf
        sjmp    l_cdbb
l_cdad:
        mov     dptr,#0xe7a8
        movx    a,@dptr
        anl     a,#0xdf
        sjmp    l_cdc6
l_cdb5:
        mov     dptr,#0xe7a8
        movx    a,@dptr
        orl     a,#0x20
l_cdbb:
        movx    @dptr,a
        anl     a,#0xef
        movx    @dptr,a
        ret
l_cdc0:
        mov     dptr,#0xe7a8
        movx    a,@dptr
        orl     a,#0x20
l_cdc6:
        movx    @dptr,a
        orl     a,#0x10
        movx    @dptr,a
l_cdca:
        ret

        .org    0xcdcb
f_cdcb:
        mov     a,r7
        dec     a
        jz      l_cde1
        dec     a
        jz      l_cde9
        dec     a
        jz      l_cdf4
        add     a,#0x03
        jnz     l_cdfe
        mov     dptr,#0xe7a8
        movx    a,@dptr
        anl     a,#0x7f
        sjmp    l_cdef
l_cde1:
        mov     dptr,#0xe7a8
        movx    a,@dptr
        anl     a,#0x7f
        sjmp    l_cdfa
l_cde9:
        mov     dptr,#0xe7a8
        movx    a,@dptr
        orl     a,#0x80
l_cdef:
        movx    @dptr,a
        anl     a,#0xbf
        movx    @dptr,a
        ret
l_cdf4:
        mov     dptr,#0xe7a8
        movx    a,@dptr
        orl     a,#0x80
l_cdfa:
        movx    @dptr,a
        orl     a,#0x40
        movx    @dptr,a
l_cdfe:
        ret

        .org    0xcdff
f_cdff:
        mov     a,r7
        dec     a
        jz      l_ce15
        dec     a
        jz      l_ce20
        dec     a
        jz      l_ce28
        add     a,#0x03
        jnz     l_ce32
        mov     dptr,#0xf048
        movx    a,@dptr
        anl     a,#0xef
        sjmp    l_ce1b
l_ce15:
        mov     dptr,#0xf048
        movx    a,@dptr
        orl     a,#0x10
l_ce1b:
        movx    @dptr,a
        anl     a,#0xdf
        movx    @dptr,a
        ret
l_ce20:
        mov     dptr,#0xf048
        movx    a,@dptr
        anl     a,#0xef
        sjmp    l_ce2e
l_ce28:
        mov     dptr,#0xf048
        movx    a,@dptr
        orl     a,#0x10
l_ce2e:
        movx    @dptr,a
        orl     a,#0x20
        movx    @dptr,a
l_ce32:
        ret

        .org    0xce33
f_ce33:
        mov     dptr,#0x04eb
        mov     a,r7
        movx    @dptr,a
        mov     r5,#0x01
        mov     r7,#0xff
        lcall   f_ba32
        mov     r5,#0x01
        mov     r7,#0xff
        lcall   f_ba32
        mov     r5,#0x01
        mov     r7,#0xff
        lcall   f_ba32
        mov     dptr,#0x04eb
        movx    a,@dptr
        dec     a
        jz      l_ce5d
        dec     a
        jz      l_ce5d
        add     a,#0x02
        jnz     l_ce64
        sjmp    l_ce5d
l_ce5d:
        clr     a
        mov     r5,a
        mov     r7,#0xff
        lcall   f_ba32
l_ce64:
        ret

        .org    0xce65
f_ce65:
        mov     r6,#0xff
        mov     dptr,#board_type
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r1,a
        mov     dptr,#tx_route
        movx    a,@dptr
        add     a,r1
        mov     r5,a
        mov     dptr,#t_e602
        movc    a,@a+dptr
        cjne    a,ar7,l_ce7e
        clr     a
        mov     r6,a
l_ce7e:
        mov     a,r5
        mov     dptr,#t_e622
        movc    a,@a+dptr
        cjne    a,ar7,l_ce88
        mov     r6,#0x01
l_ce88:
        mov     a,r6
        cpl     a
        jz      l_ce91
        mov     r7,ar6
        ljmp    l_562d
l_ce91:
        clr     a
        mov     r7,a
        mov     r6,a
        mov     r5,a
        mov     r4,a
        ret

        .org    0xce97
f_ce97:
        clr     a
        mov     dptr,#0x04ff
        movx    @dptr,a
        mov     r6,#0xff
        mov     dptr,#board_type
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r4,a
        mov     dptr,#tx_route
        movx    a,@dptr
        add     a,r4
        mov     r4,a
        mov     dptr,#t_e682
        movc    a,@a+dptr
        cjne    a,ar7,l_ceb5
        clr     a
        mov     r6,a
l_ceb5:
        mov     a,r4
        mov     dptr,#t_e6a2
        movc    a,@a+dptr
        cjne    a,ar7,l_cebf
        mov     r6,#0x01
l_cebf:
        mov     a,r6
        cpl     a
        jz      l_cec8
        mov     r7,ar6
        lcall   f_d6be
l_cec8:
        ret

        .org    0xcec9
f_cec9:
        clr     a
        mov     dptr,#0x04ff
        movx    @dptr,a
        mov     r6,#0xff
        mov     dptr,#board_type
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r4,a
        mov     dptr,#tx_route
        movx    a,@dptr
        add     a,r4
        mov     r4,a
        mov     dptr,#t_e682
        movc    a,@a+dptr
        cjne    a,ar7,l_cee7
        clr     a
        mov     r6,a
l_cee7:
        mov     a,r4
        mov     dptr,#t_e6a2
        movc    a,@a+dptr
        cjne    a,ar7,l_cef1
        mov     r6,#0x01
l_cef1:
        mov     a,r6
        cpl     a
        jz      l_cefa
        mov     r7,ar6
        lcall   f_d69b
l_cefa:
        ret

        .org    0xcefb
f_cefb:
        mov     a,r7
        jnz     l_cf00
        sjmp    l_cf11
l_cf00:
        mov     dptr,#0xf07c
        movx    a,@dptr
        clr     c
        subb    a,#0x1e
        jc      l_cf10
        mov     dptr,#0xf00b
        movx    a,@dptr
        jnb     acc.3,l_cf18
l_cf10:
        clr     a
l_cf11:
        mov     r7,a
        lcall   f_c6a7
        ljmp    f_ddfd
l_cf18:
        mov     r7,#0x01
        lcall   f_ddfd
        mov     dptr,#0xf077
        movx    a,@dptr
        jnb     acc.4,l_cf27
        dec     r7
        sjmp    l_cf29
l_cf27:
        mov     r7,#0x01
l_cf29:
        lcall   f_c6a7
        ret

        .org    0xcf2d
f_cf2d:
        clr     a
        mov     r6,a
        mov     a,r7
        dec     a
        jz      l_cf41
        dec     a
        jz      l_cf45
        dec     a
        jz      l_cf49
        add     a,#0x03
        jnz     l_cf4b
        mov     r6,#0x08
        sjmp    l_cf4b
l_cf41:
        mov     r6,#0x04
        sjmp    l_cf4b
l_cf45:
        mov     r6,#0x02
        sjmp    l_cf4b
l_cf49:
        mov     r6,#0x01
l_cf4b:
        mov     a,r5
        mov     dptr,#0xf04e
        jnz     l_cf5a
        movx    a,@dptr
        mov     r7,a
        mov     a,r6
        cpl     a
        mov     r6,a
        mov     a,r7
        anl     a,r6
        movx    @dptr,a
        ret
l_cf5a:
        movx    a,@dptr
        orl     a,r6
        movx    @dptr,a
        ret

        .org    0xcf5e
f_cf5e:
        mov     dptr,#0x0500
        mov     a,r7
        movx    @dptr,a
        jnz     l_cf76
        mov     dptr,#0xe25e
        movx    a,@dptr
        anl     a,#0x8f
        movx    @dptr,a
        orl     a,#0x40
        movx    @dptr,a
        mov     r7,#0x64
        mov     r6,#0x00
        lcall   delay_us
l_cf76:
        mov     dptr,#0x0500
        movx    a,@dptr
        cjne    a,#0x01,l_cf8e
        mov     dptr,#0xe27e
        movx    a,@dptr
        anl     a,#0x8f
        movx    @dptr,a
        orl     a,#0x40
        movx    @dptr,a
        mov     r7,#0x64
        mov     r6,#0x00
        lcall   delay_us
l_cf8e:
        ret

        .org    0xcf8f
f_cf8f:
        mov     dptr,#0xe556
        mov     a,#0x61
        movx    @dptr,a
        mov     dptr,#0xe557
        mov     a,#0xa8
        movx    @dptr,a
        mov     dptr,#0xe552
        mov     a,#0xc7
        movx    @dptr,a
        mov     dptr,#0xe566
        mov     a,#0x61
        movx    @dptr,a
        mov     dptr,#0xe567
        mov     a,#0xa8
        movx    @dptr,a
        mov     dptr,#0xe562
        mov     a,#0xc7
        movx    @dptr,a
        mov     dptr,#0xe766
        mov     a,#0x37
        movx    @dptr,a
        mov     dptr,#0xe765
        mov     a,#0xf4
        movx    @dptr,a
        ret

        .org    0xcfc0
f_cfc0:
        mov     a,r5
        setb    c
        subb    a,#0x00
        mov     r6,#0x23
        jc      l_cfca
        mov     r6,#0x4d
l_cfca:
        mov     a,r7
        dec     a
        jz      l_cfde
        dec     a
        jz      l_cfe4
        dec     a
        jz      l_cfea
        add     a,#0x03
        jnz     l_cfef
        mov     dptr,#0xe70a
        mov     a,r6
        movx    @dptr,a
        ret
l_cfde:
        mov     dptr,#0xe71a
        mov     a,r6
        movx    @dptr,a
        ret
l_cfe4:
        mov     dptr,#0xe72a
        mov     a,r6
        movx    @dptr,a
        ret
l_cfea:
        mov     dptr,#0xe73a
        mov     a,r6
        movx    @dptr,a
l_cfef:
        ret

; 信号のクロックがあれば1を返す。
        .org    0xcff0
rx_clock_present:
        mov     r6,#0xff
        mov     dptr,#board_type
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r1,a
        mov     dptr,#tx_route
        movx    a,@dptr
        add     a,r1
        mov     r5,a
        mov     dptr,#t_e602
        movc    a,@a+dptr
        cjne    a,ar7,l_d009
        clr     a
        mov     r6,a
l_d009:
        mov     a,r5
        mov     dptr,#t_e622
        movc    a,@a+dptr
        cjne    a,ar7,l_d013
        mov     r6,#0x01
l_d013:
        mov     a,r6
        cpl     a
        jz      l_d01c
        mov     r7,ar6
        ljmp    rx_clock_present_hw
l_d01c:
        mov     r7,#0x00
        ret

        .org    0xd01f
f_d01f:
        mov     a,r7
        dec     a
        jz      l_d03a
        inc     a
        jnz     l_d04d
        mov     a,r5
        mov     dptr,#0xe530
        cjne    a,#0x01,l_d035
        movx    a,@dptr
        orl     a,#0x02
        movx    @dptr,a
        anl     a,#0xfd
        movx    @dptr,a
        ret
l_d035:
        movx    a,@dptr
        orl     a,#0x02
        movx    @dptr,a
        ret
l_d03a:
        mov     a,r5
        mov     dptr,#0xe530
        cjne    a,#0x01,l_d049
        movx    a,@dptr
        orl     a,#0x08
        movx    @dptr,a
        anl     a,#0xf7
        movx    @dptr,a
        ret
l_d049:
        movx    a,@dptr
        orl     a,#0x08
        movx    @dptr,a
l_d04d:
        ret

        .org    0xd04e
f_d04e:
        mov     a,r7
        dec     a
        jz      l_d069
        inc     a
        jnz     l_d07c
        mov     a,r5
        mov     dptr,#0xe531
        cjne    a,#0x01,l_d064
        movx    a,@dptr
        orl     a,#0x20
        movx    @dptr,a
        anl     a,#0xdf
        movx    @dptr,a
        ret
l_d064:
        movx    a,@dptr
        orl     a,#0x20
        movx    @dptr,a
        ret
l_d069:
        mov     a,r5
        mov     dptr,#0xe531
        cjne    a,#0x01,l_d078
        movx    a,@dptr
        orl     a,#0x80
        movx    @dptr,a
        anl     a,#0x7f
        movx    @dptr,a
        ret
l_d078:
        movx    a,@dptr
        orl     a,#0x80
        movx    @dptr,a
l_d07c:
        ret

        .org    0xd07d
f_d07d:
        mov     a,r7
        dec     a
        jz      l_d098
        inc     a
        jnz     l_d0ab
        mov     a,r5
        mov     dptr,#0xe531
        cjne    a,#0x01,l_d093
        movx    a,@dptr
        orl     a,#0x08
        movx    @dptr,a
        anl     a,#0xf7
        movx    @dptr,a
        ret
l_d093:
        movx    a,@dptr
        orl     a,#0x08
        movx    @dptr,a
        ret
l_d098:
        mov     a,r5
        mov     dptr,#0xe531
        cjne    a,#0x01,l_d0a7
        movx    a,@dptr
        orl     a,#0x02
        movx    @dptr,a
        anl     a,#0xfd
        movx    @dptr,a
        ret
l_d0a7:
        movx    a,@dptr
        orl     a,#0x02
        movx    @dptr,a
l_d0ab:
        ret

        .org    0xd0ac
f_d0ac:
        mov     a,r7
        dec     a
        jz      l_d0c7
        inc     a
        jnz     l_d0da
        mov     a,r5
        mov     dptr,#0xe532
        cjne    a,#0x01,l_d0c2
        movx    a,@dptr
        orl     a,#0x02
        movx    @dptr,a
        anl     a,#0xfd
        movx    @dptr,a
        ret
l_d0c2:
        movx    a,@dptr
        orl     a,#0x02
        movx    @dptr,a
        ret
l_d0c7:
        mov     a,r5
        mov     dptr,#0xe532
        cjne    a,#0x01,l_d0d6
        movx    a,@dptr
        orl     a,#0x08
        movx    @dptr,a
        anl     a,#0xf7
        movx    @dptr,a
        ret
l_d0d6:
        movx    a,@dptr
        orl     a,#0x08
        movx    @dptr,a
l_d0da:
        ret

        .org    0xd0db
f_d0db:
        mov     dptr,#t_1000
        clr     a
        movc    a,@a+dptr
        mov     dptr,#0xe096
        movx    @dptr,a
        mov     dptr,#t_1001
        clr     a
        movc    a,@a+dptr
        mov     dptr,#0xe097
        movx    @dptr,a
        mov     dptr,#t_1002
        clr     a
        movc    a,@a+dptr
        mov     dptr,#0xe098
        movx    @dptr,a
        mov     dptr,#t_1003
        clr     a
        movc    a,@a+dptr
        mov     dptr,#0xe099
        movx    @dptr,a
        mov     dptr,#t_1004
        clr     a
        movc    a,@a+dptr
        mov     dptr,#0xe09a
        movx    @dptr,a
        ret

        .org    0xd109
f_d109:
        clr     a
        mov     r6,a
        mov     a,r7
        dec     a
        jz      l_d124
        inc     a
        jnz     l_d134
        mov     dptr,#0xe787
        movx    a,@dptr
        jnb     acc.1,l_d134
        mov     dptr,#0xe77e
        movx    a,@dptr
        jnb     acc.7,l_d134
        mov     r6,#0x01
        sjmp    l_d134
l_d124:
        mov     dptr,#0xe797
        movx    a,@dptr
        jnb     acc.1,l_d134
        mov     dptr,#0xe77f
        movx    a,@dptr
        jnb     acc.7,l_d134
        mov     r6,#0x01
l_d134:
        mov     r7,ar6
        ret

        .org    0xd137
f_d137:
        clr     a
        mov     r6,a
        mov     a,r7
        dec     a
        jz      l_d152
        inc     a
        jnz     l_d162
        mov     dptr,#0xe7b7
        movx    a,@dptr
        jnb     acc.1,l_d162
        mov     dptr,#0xe7d1
        movx    a,@dptr
        jnb     acc.0,l_d162
        mov     r6,#0x01
        sjmp    l_d162
l_d152:
        mov     dptr,#0xe7c7
        movx    a,@dptr
        jnb     acc.1,l_d162
        mov     dptr,#0xe7d1
        movx    a,@dptr
        jnb     acc.1,l_d162
        mov     r6,#0x01
l_d162:
        mov     r7,ar6
        ret

        .org    0xd165
s_d165:
        .db     0x0d,0x0a
        .ascii  "TX%bx scdc21 fail"
        .db     0x00
s_d179:
        .db     0x0d,0x0a
        .ascii  "TX%bx HDCP %bx:%bx:%bx"
        .db     0x00

        .org    0xd192
f_d192:
        mov     r6,#0xff
        mov     dptr,#board_type
        movx    a,@dptr
        swap    a
        anl     a,#0xf0
        mov     r4,a
        mov     dptr,#tx_route
        movx    a,@dptr
        add     a,r4
        mov     r4,a
        mov     dptr,#t_e682
        movc    a,@a+dptr
        cjne    a,ar7,l_d1ab
        clr     a
        mov     r6,a
l_d1ab:
        mov     a,r4
        mov     dptr,#t_e6a2
        movc    a,@a+dptr
        cjne    a,ar7,l_d1b5
        mov     r6,#0x01
l_d1b5:
        mov     a,r6
        cpl     a
        jz      l_d1be
        mov     r7,ar6
        lcall   f_c769
l_d1be:
        ret

        .org    0xd1bf
f_d1bf:
        mov     r4,ar7
        mov     a,r5
        jnz     l_d1eb
        mov     a,r7
        mov     dptr,#t_e962
        movc    a,@a+dptr
        mov     dptr,#0xeb1d
        jz      l_d1d4
        movx    a,@dptr
        orl     a,#0x40
        movx    @dptr,a
        sjmp    l_d1d8
l_d1d4:
        movx    a,@dptr
        anl     a,#0xbf
        movx    @dptr,a
l_d1d8:
        mov     a,r4
        mov     dptr,#t_e982
        movc    a,@a+dptr
        mov     dptr,#0xeb1d
        jz      l_d1e7
        movx    a,@dptr
        orl     a,#0x04
        movx    @dptr,a
        ret
l_d1e7:
        movx    a,@dptr
        anl     a,#0xfb
        movx    @dptr,a
l_d1eb:
        ret
l_d1ec:
        mov     r4,ar7
        mov     a,r5
        jnz     l_d218
        mov     a,r7
        mov     dptr,#t_e9a2
        movc    a,@a+dptr
        mov     dptr,#0xee1d
        jz      l_d201
        movx    a,@dptr
        orl     a,#0x40
        movx    @dptr,a
        sjmp    l_d205
l_d201:
        movx    a,@dptr
        anl     a,#0xbf
        movx    @dptr,a
l_d205:
        mov     a,r4
        mov     dptr,#t_e9c2
        movc    a,@a+dptr
        mov     dptr,#0xee1d
        jz      l_d214
        movx    a,@dptr
        orl     a,#0x04
        movx    @dptr,a
        ret
l_d214:
        movx    a,@dptr
        anl     a,#0xfb
        movx    @dptr,a
l_d218:
        ret

        .org    0xd219
f_d219:
        mov     a,r7
        cpl     a
        jz      l_d244
        mov     dptr,#0x0bff
        mov     a,#0x01
        movx    @dptr,a
        clr     a
        mov     dptr,#0x0bfe
        movx    @dptr,a
        mov     r7,a
        mov     r6,#0x48
        lcall   f_dd4b
        mov     dptr,#0x0bff
        movx    a,@dptr
        mov     r7,a
        mov     a,#0x44
        mov     r6,a
        lcall   f_dd4b
        mov     dptr,#0x0bfe
        movx    a,@dptr
        mov     r7,a
        mov     a,#0x46
        mov     r6,a
        lcall   f_dd4b
l_d244:
        ret

        .org    0xd245
f_d245:
        mov     a,r7
        dec     a
        jz      l_d25b
        inc     a
        jnz     l_d26f
        mov     dptr,#0xf242
        movx    a,@dptr
        anl     a,#0xf0
        movx    @dptr,a
        orl     a,#0x0f
        movx    @dptr,a
        mov     dptr,#0xf243
        sjmp    l_d268
l_d25b:
        mov     dptr,#0xf342
        movx    a,@dptr
        anl     a,#0xf0
        movx    @dptr,a
        orl     a,#0x0f
        movx    @dptr,a
        mov     dptr,#0xf343
l_d268:
        movx    a,@dptr
        anl     a,#0xfb
        movx    @dptr,a
        orl     a,#0x04
        movx    @dptr,a
l_d26f:
        ret

        .org    0xd270
f_d270:
        mov     a,r7
        dec     a
        jz      l_d286
        inc     a
        jnz     l_d29a
        mov     dptr,#0xe175
        movx    a,@dptr
        anl     a,#0xfe
        movx    @dptr,a
        orl     a,#0x01
        movx    @dptr,a
        mov     dptr,#0xe7b0
        sjmp    l_d293
l_d286:
        mov     dptr,#0xe175
        movx    a,@dptr
        anl     a,#0xfd
        movx    @dptr,a
        orl     a,#0x02
        movx    @dptr,a
        mov     dptr,#0xe7c0
l_d293:
        movx    a,@dptr
        anl     a,#0x7f
        movx    @dptr,a
        orl     a,#0x80
        movx    @dptr,a
l_d29a:
        ret

        .org    0xd29b
f_d29b:
        mov     a,r7
        dec     a
        jz      l_d2ae
        inc     a
        jnz     l_d2c5
        mov     a,r5
        setb    c
        subb    a,#0x00
        mov     dptr,#0xea00
        movx    a,@dptr
        jc      l_d2bf
        sjmp    l_d2b8
l_d2ae:
        mov     a,r5
        setb    c
        subb    a,#0x00
        mov     dptr,#0xea01
        movx    a,@dptr
        jc      l_d2bf
l_d2b8:
        anl     a,#0xef
        movx    @dptr,a
        orl     a,#0x04
        movx    @dptr,a
        ret
l_d2bf:
        orl     a,#0x10
        movx    @dptr,a
        anl     a,#0xfb
        movx    @dptr,a
l_d2c5:
        ret
l_d2c6:
        mov     a,r7
        dec     a
        jz      l_d2de
        inc     a
        jnz     l_d2f0
        mov     a,r5
        setb    c
        subb    a,#0x00
        jc      l_d2d8
        mov     dptr,#0xea03
        sjmp    l_d2e7
l_d2d8:
        clr     a
        mov     dptr,#0xea03
        movx    @dptr,a
        ret
l_d2de:
        mov     a,r5
        setb    c
        subb    a,#0x00
        jc      l_d2eb
        mov     dptr,#0xea05
l_d2e7:
        mov     a,#0x10
        movx    @dptr,a
        ret
l_d2eb:
        clr     a
        mov     dptr,#0xea05
        movx    @dptr,a
l_d2f0:
        ret

        .org    0xd2f1
f_d2f1:
        lcall   f_de8f
        lcall   f_dea5
        clr     a
        mov     r6,a
        mov     r5,a
l_d2fa:
        lcall   f_de79
        mov     a,r6
        add     a,acc
        mov     r6,a
        lcall   f_de6d
        mov     a,r7
        jz      l_d308
        inc     r6
l_d308:
        lcall   f_de84
        inc     r5
        mov     a,r5
        cjne    a,#0x08,l_d2fa
        lcall   f_de8f
        lcall   f_de79
        lcall   f_de84
        mov     r7,ar6
        ret

        .org    0xd31c
f_d31c:
        mov     dptr,#0x04f8
        mov     a,r7
        movx    @dptr,a
        clr     a
        inc     dptr
        movx    @dptr,a
        mov     a,r5
        mov     dptr,#0x04f8
        jnz     l_d339
        movx    a,@dptr
        mov     r7,a
        lcall   tx_print_change
        mov     dptr,#0x04f9
        mov     a,r7
        movx    @dptr,a
        mov     dptr,#0x04f8
        sjmp    l_d339
l_d339:
        movx    a,@dptr
        mov     r7,a
        mov     r5,#0x01
        lcall   f_d0ac
        mov     dptr,#0x04f9
        movx    a,@dptr
        mov     r7,a
        ret

        .org    0xd346
f_d346:
        mov     a,r7
        dec     a
        jz      l_d35b
        dec     a
        jz      l_d362
        dec     a
        jz      l_d369
        add     a,#0x03
        jnz     l_d36f
        mov     dptr,#0xe550
        mov     a,#0x06
        movx    @dptr,a
        ret
l_d35b:
        mov     dptr,#0xe550
        mov     a,#0x0e
        movx    @dptr,a
        ret
l_d362:
        mov     dptr,#0xe550
        mov     a,#0x26
        movx    @dptr,a
        ret
l_d369:
        mov     dptr,#0xe550
        mov     a,#0x2e
        movx    @dptr,a
l_d36f:
        ret

        .org    0xd370
f_d370:
        mov     a,r7
        dec     a
        jz      l_d385
        dec     a
        jz      l_d38c
        dec     a
        jz      l_d393
        add     a,#0x03
        jnz     l_d399
        mov     dptr,#0xe560
        mov     a,#0x06
        movx    @dptr,a
        ret
l_d385:
        mov     dptr,#0xe560
        mov     a,#0x0e
        movx    @dptr,a
        ret
l_d38c:
        mov     dptr,#0xe560
        mov     a,#0x26
        movx    @dptr,a
        ret
l_d393:
        mov     dptr,#0xe560
        mov     a,#0x2e
        movx    @dptr,a
l_d399:
        ret

; PCに見せる接続検知(HPD)を切り替える。引数r7=ポート、r5=1で接続、0で切断。
        .org    0xd39a
rx_set_hpd:
        mov     dptr,#0x04ff
        mov     a,r7
        movx    @dptr,a
        inc     dptr
        mov     a,r5
        movx    @dptr,a
        mov     r5,#0x00
        jnz     l_d3a8
        mov     r5,#0x01
l_d3a8:
        lcall   rx_hpd_gpio
        mov     dptr,#0x04ff
        movx    a,@dptr
        mov     r7,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        lcall   f_cf2d
        mov     dptr,#0x04ff
        movx    a,@dptr
        mov     r7,a
        inc     dptr
        movx    a,@dptr
        mov     r5,a
        ljmp    l_170a

; デバッグ用UARTに1文字を送る。前の文字を送り終わるまで待つ。
        .org    0xd3c1
putchar:
        mov     a,r7
        cjne    a,#0x0a,uart_send
        mov     a,#0x0d
        lcall   uart_send
        mov     a,#0x0a

        .org    0xd3cc
uart_send:
        jnb     scon.0,l_d3e0
        mov     r0,sbuf
        cjne    r0,#0x13,l_d3e0
        clr     scon.0
l_d3d6:
        jnb     scon.0,l_d3d6
        mov     r0,sbuf
        clr     scon.0
        cjne    r0,#0x11,l_d3d6
l_d3e0:
        jnb     scon.1,l_d3e0
        clr     scon.1
        mov     sbuf,a
        ret

        .org    0xd3e8
f_d3e8:
        mov     a,r7
        dec     a
        jz      l_d3fb
        dec     a
        jz      l_d400
        dec     a
        jz      l_d405
        add     a,#0x03
        jnz     l_d40d
        mov     dptr,#0xe70a
        sjmp    l_d408
l_d3fb:
        mov     dptr,#0xe71a
        sjmp    l_d408
l_d400:
        mov     dptr,#0xe72a
        sjmp    l_d408
l_d405:
        mov     dptr,#0xe73a
l_d408:
        movx    a,@dptr
        anl     a,#0xf8
        movx    @dptr,a
        movx    @dptr,a
l_d40d:
        ret

        .org    0xd40e
f_d40e:
        clr     a
        mov     r6,a
l_d410:
        mov     a,r7
        jnb     acc.7,l_d419
        lcall   f_de8f
        sjmp    l_d41c
l_d419:
        lcall   f_de9a
l_d41c:
        lcall   f_de79
        mov     a,r7
        add     a,acc
        mov     r7,a
        lcall   f_de84
        inc     r6
        mov     a,r6
        cjne    a,#0x08,l_d410
        lcall   f_de8f
        lcall   f_de79
        ljmp    f_de84

        .org    0xd434
f_d434:
        mov     dptr,#0x04eb
        mov     a,r7
        movx    @dptr,a
        mov     r5,#0x01
        mov     r7,#0xff
        lcall   f_ba32
        mov     r5,#0x01
        mov     r7,#0xff
        lcall   f_ba32
        mov     dptr,#0x04eb
        movx    a,@dptr
        dec     a
        jz      l_d451
        inc     a
        jnz     l_d458
l_d451:
        clr     a
        mov     r5,a
        mov     r7,#0xff
        lcall   f_ba32
l_d458:
        ret

        .org    0xd459
f_d459:
        mov     dptr,#0x0af6
        movx    a,@dptr
        jnz     l_d46e
        mov     dptr,#0x0acb
        movx    a,@dptr
        setb    c
        subb    a,#0x00
        jc      l_d46e
        lcall   f_d748
        lcall   f_dedd
l_d46e:
        mov     dptr,#0x0af6
        movx    a,@dptr
        setb    c
        subb    a,#0x00
        jc      l_d47d
        movx    a,@dptr
        dec     a
        movx    @dptr,a
        lcall   cec_print_tx
l_d47d:
        ret

        .org    0xd47e
f_d47e:
        mov     a,r7
        dec     a
        jz      l_d494
        inc     a
        jnz     l_d4a2
        mov     dptr,#0xf000
        movx    a,@dptr
        orl     a,#0x10
        movx    @dptr,a
        mov     dptr,#0xe5c0
        movx    a,@dptr
        anl     a,#0xfd
        movx    @dptr,a
        ret
l_d494:
        mov     dptr,#0xf000
        movx    a,@dptr
        anl     a,#0xef
        movx    @dptr,a
        mov     dptr,#0xe5c0
        movx    a,@dptr
        orl     a,#0x02
        movx    @dptr,a
l_d4a2:
        ret

        .org    0xd4a3
f_d4a3:
        clr     a
        mov     r5,a
        mov     r4,a
        mov     a,r7
        dec     a
        jz      l_d4b6
        inc     a
        jnz     l_d4c3
        mov     a,r5
        mov     r5,#0x00
        mov     r4,a
        mov     dptr,#0xe559
        sjmp    l_d4bd
l_d4b6:
        mov     a,r5
        mov     r5,#0x00
        mov     r4,a
        mov     dptr,#0xe569
l_d4bd:
        movx    a,@dptr
        add     a,r5
        mov     r5,a
        clr     a
        addc    a,r4
        mov     r4,a
l_d4c3:
        mov     r6,ar4
        mov     r7,ar5
        ret

        .org    0xd4c8
f_d4c8:
        mov     a,r7
        dec     a
        jz      l_d4db
        inc     a
        jnz     l_d4ec
        mov     a,r5
        setb    c
        subb    a,#0x00
        mov     dptr,#0xea00
        movx    a,@dptr
        jc      l_d4e9
        sjmp    l_d4e5
l_d4db:
        mov     a,r5
        setb    c
        subb    a,#0x00
        mov     dptr,#0xea01
        movx    a,@dptr
        jc      l_d4e9
l_d4e5:
        orl     a,#0x08
        movx    @dptr,a
        ret
l_d4e9:
        anl     a,#0xf7
        movx    @dptr,a
l_d4ec:
        ret

        .org    0xd4ed
f_d4ed:
        mov     a,r7
        dec     a
        jz      l_d500
        inc     a
        jnz     l_d511
        mov     a,r5
        setb    c
        subb    a,#0x00
        mov     dptr,#0xe300
        movx    a,@dptr
        jc      l_d50e
        sjmp    l_d50a
l_d500:
        mov     a,r5
        setb    c
        subb    a,#0x00
        mov     dptr,#0xe310
        movx    a,@dptr
        jc      l_d50e
l_d50a:
        orl     a,#0x10
        movx    @dptr,a
        ret
l_d50e:
        anl     a,#0xef
        movx    @dptr,a
l_d511:
        ret

        .org    0xd512
f_d512:
        mov     a,r7
        dec     a
        jz      l_d525
        inc     a
        jnz     l_d536
        mov     a,r5
        setb    c
        subb    a,#0x00
        mov     dptr,#0xe140
        movx    a,@dptr
        jc      l_d533
        sjmp    l_d52f
l_d525:
        mov     a,r5
        setb    c
        subb    a,#0x00
        mov     dptr,#0xe143
        movx    a,@dptr
        jc      l_d533
l_d52f:
        orl     a,#0x10
        movx    @dptr,a
        ret
l_d533:
        anl     a,#0xef
        movx    @dptr,a
l_d536:
        ret

        .org    0xd537
f_d537:
        mov     a,r7
        dec     a
        jz      l_d54a
        inc     a
        jnz     l_d55b
        mov     a,r5
        setb    c
        subb    a,#0x00
        mov     dptr,#0xeb06
        movx    a,@dptr
        jc      l_d558
        sjmp    l_d554
l_d54a:
        mov     a,r5
        setb    c
        subb    a,#0x00
        mov     dptr,#0xee06
        movx    a,@dptr
        jc      l_d558
l_d554:
        orl     a,#0x80
        movx    @dptr,a
        ret
l_d558:
        anl     a,#0x7f
        movx    @dptr,a
l_d55b:
        ret

        .org    0xd55c
f_d55c:
        mov     dptr,#0x04eb
        mov     a,r7
        movx    @dptr,a
        mov     r5,#0x01
        mov     r7,#0xff
        lcall   f_ba32
        mov     r5,#0x01
        mov     r7,#0xff
        lcall   f_ba32
        mov     dptr,#0x04eb
        movx    a,@dptr
        jz      l_d578
        dec     a
        jnz     l_d57f
l_d578:
        clr     a
        mov     r5,a
        mov     r7,#0xff
        lcall   f_ba32
l_d57f:
        ret

        .org    0xd580
f_d580:
        mov     dptr,#0x0504
        mov     a,r7
        movx    @dptr,a
        lcall   f_dda8
        mov     a,r7
        mov     r7,#0x00
        mov     r6,a
        push    ar6
        push    ar7
        mov     dptr,#0x0504
        movx    a,@dptr
        mov     r7,a
        lcall   f_ddb9
        mov     a,r7
        mov     r5,a
        pop     acc
        add     a,r5
        mov     r7,a
        pop     acc
        addc    a,#0x00
        mov     r6,a
        ret

        .org    0xd5a4
s_d5a4:
        .db     0x0d,0x0a
        .ascii  "Hdcp Key Valid"
        .db     0x00
s_d5b5:
        .db     0x0d,0x0a
        .ascii  "Hdcp Key Invalid"
        .db     0x00

        .org    0xd5c8
f_d5c8:
        mov     a,r7
        dec     a
        jz      l_d5db
        dec     a
        jz      l_d5e0
        dec     a
        jz      l_d5e5
        add     a,#0x03
        jnz     l_d5eb
        mov     dptr,#0xe214
        sjmp    l_d5e8
l_d5db:
        mov     dptr,#0xe21c
        sjmp    l_d5e8
l_d5e0:
        mov     dptr,#0xe224
        sjmp    l_d5e8
l_d5e5:
        mov     dptr,#0xe22c
l_d5e8:
        mov     a,#0x20
        movx    @dptr,a
l_d5eb:
        ret

        .org    0xd5ec
f_d5ec:
        mov     a,r7
        dec     a
        jz      l_d5fe
        inc     a
        jnz     l_d60e
        mov     a,r5
        mov     dptr,#0xe250
        cjne    a,#0x01,l_d5fc
        sjmp    l_d605
l_d5fc:
        sjmp    l_d60a
l_d5fe:
        mov     a,r5
        mov     dptr,#0xe270
        cjne    a,#0x01,l_d60a
l_d605:
        movx    a,@dptr
        orl     a,#0x3e
        movx    @dptr,a
        ret
l_d60a:
        movx    a,@dptr
        anl     a,#0xc1
        movx    @dptr,a
l_d60e:
        ret

        .org    0xd60f
f_d60f:
        mov     a,r7
        dec     a
        jz      l_d621
        inc     a
        jnz     l_d631
        mov     a,r5
        mov     dptr,#0xe340
        cjne    a,#0x01,l_d61f
        sjmp    l_d628
l_d61f:
        sjmp    l_d62d
l_d621:
        mov     a,r5
        mov     dptr,#0xe350
        cjne    a,#0x01,l_d62d
l_d628:
        movx    a,@dptr
        orl     a,#0xdc
        movx    @dptr,a
        ret
l_d62d:
        movx    a,@dptr
        anl     a,#0x23
        movx    @dptr,a
l_d631:
        ret

        .org    0xd632
f_d632:
        mov     a,r7
        dec     a
        jz      l_d644
        inc     a
        jnz     l_d654
        mov     a,r5
        mov     dptr,#0xe300
        cjne    a,#0x01,l_d642
        sjmp    l_d64b
l_d642:
        sjmp    l_d650
l_d644:
        mov     a,r5
        mov     dptr,#0xe310
        cjne    a,#0x01,l_d650
l_d64b:
        movx    a,@dptr
        orl     a,#0x20
        movx    @dptr,a
        ret
l_d650:
        movx    a,@dptr
        anl     a,#0xdf
        movx    @dptr,a
l_d654:
        ret

        .org    0xd655
f_d655:
        mov     a,r7
        dec     a
        jz      l_d667
        inc     a
        jnz     l_d677
        mov     a,r5
        mov     dptr,#0xe2f8
        cjne    a,#0x01,l_d665
        sjmp    l_d66e
l_d665:
        sjmp    l_d673
l_d667:
        mov     a,r5
        mov     dptr,#0xe2fc
        cjne    a,#0x01,l_d673
l_d66e:
        movx    a,@dptr
        orl     a,#0x01
        movx    @dptr,a
        ret
l_d673:
        movx    a,@dptr
        anl     a,#0xfe
        movx    @dptr,a
l_d677:
        ret

        .org    0xd678
f_d678:
        mov     a,r7
        dec     a
        jz      l_d68a
        inc     a
        jnz     l_d69a
        mov     a,r5
        mov     dptr,#0xe784
        cjne    a,#0x01,l_d688
        sjmp    l_d691
l_d688:
        sjmp    l_d696
l_d68a:
        mov     a,r5
        mov     dptr,#0xe794
        cjne    a,#0x01,l_d696
l_d691:
        movx    a,@dptr
        orl     a,#0x40
        movx    @dptr,a
        ret
l_d696:
        movx    a,@dptr
        anl     a,#0xbf
        movx    @dptr,a
l_d69a:
        ret

        .org    0xd69b
f_d69b:
        mov     a,r7
        dec     a
        jz      l_d6ad
        inc     a
        jnz     l_d6bd
        mov     a,r5
        mov     dptr,#0xf24f
        cjne    a,#0x01,l_d6ab
        sjmp    l_d6b4
l_d6ab:
        sjmp    l_d6b9
l_d6ad:
        mov     a,r5
        mov     dptr,#0xf34f
        cjne    a,#0x01,l_d6b9
l_d6b4:
        movx    a,@dptr
        orl     a,#0x80
        movx    @dptr,a
        ret
l_d6b9:
        movx    a,@dptr
        anl     a,#0x7f
        movx    @dptr,a
l_d6bd:
        ret

        .org    0xd6be
f_d6be:
        mov     a,r7
        dec     a
        jz      l_d6d0
        inc     a
        jnz     l_d6e0
        mov     a,r5
        mov     dptr,#0xf250
        cjne    a,#0x01,l_d6ce
        sjmp    l_d6d7
l_d6ce:
        sjmp    l_d6dc
l_d6d0:
        mov     a,r5
        mov     dptr,#0xf350
        cjne    a,#0x01,l_d6dc
l_d6d7:
        movx    a,@dptr
        orl     a,#0x04
        movx    @dptr,a
        ret
l_d6dc:
        movx    a,@dptr
        anl     a,#0xfb
        movx    @dptr,a
l_d6e0:
        ret

        .org    0xd6e1
f_d6e1:
        mov     r4,ar7
        mov     a,r4
        cjne    a,#0xff,l_d6ea
        mov     r7,#0x00
        ret
l_d6ea:
        mov     a,r5
        jnz     l_d6f7
        lcall   f_de1d
        mov     a,r7
        anl     a,r4
        jnz     l_d701
        mov     r7,#0x01
        ret
l_d6f7:
        lcall   f_de1d
        mov     a,r7
        anl     a,r4
        jz      l_d701
        mov     r7,#0x01
        ret
l_d701:
        mov     r7,#0x00
        ret
l_d704:
        mov     a,r7
        jnz     l_d716
        mov     dptr,#0x04e0
        movx    a,@dptr
        mov     r5,#0x00
        jnz     l_d711
        mov     r5,#0x01
l_d711:
        mov     r7,#0xff
        ljmp    gpio_write
l_d716:
        mov     dptr,#0x04e0
        movx    a,@dptr
        mov     r5,#0x00
        jnz     l_d720
        mov     r5,#0x01
l_d720:
        mov     r7,#0xff
        lcall   f_ba32
        ret

; PCからの5Vがあれば1を返す。
        .org    0xd726
rx_has_5v:
        clr     a
        mov     r6,a
        mov     a,r7
        dec     a
        jz      l_d738
        dec     a
        jz      l_d73a
        dec     a
        jz      l_d738
        add     a,#0x03
        jnz     l_d745
        sjmp    l_d73e
l_d738:
        sjmp    l_d73e
l_d73a:
        mov     r7,#0x13
        sjmp    l_d740
l_d73e:
        mov     r7,#0x11
l_d740:
        lcall   gpio_read
        mov     r6,ar7
l_d745:
        mov     r7,ar6
        ret

        .org    0xd748
f_d748:
        mov     dptr,#0x0aca
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x0af5
        movx    @dptr,a
        mov     dptr,#0x0acb
        movx    a,@dptr
        mov     dptr,#0x0af6
        movx    @dptr,a
        mov     r6,#0x00
        mov     r0,#0xe5
        mov     r4,#0x0a
        mov     r5,#0x01
        mov     r3,#0x01
        mov     r2,#0x0a
        mov     r1,#0xba
        ljmp    c51_copy

        .org    0xd76a
f_d76a:
        clr     a
        mov     r6,a
        mov     a,r7
        dec     a
        jz      l_d77f
        inc     a
        jnz     l_d789
        mov     dptr,#0xe54f
        movx    a,@dptr
        anl     a,#0x30
        jz      l_d789
        mov     r6,#0x01
        sjmp    l_d789
l_d77f:
        mov     dptr,#0xe54f
        movx    a,@dptr
        anl     a,#0xc0
        jz      l_d789
        mov     r6,#0x01
l_d789:
        mov     r7,ar6
        ret

        .org    0xd78c
f_d78c:
        mov     dptr,#0x0500
        mov     a,r5
        movx    @dptr,a
        mov     a,r7
        dec     a
        jz      l_d7a1
        inc     a
        jnz     l_d7ab
        mov     dptr,#0x0500
        movx    a,@dptr
        mov     r5,a
        mov     r7,#0x02
        sjmp    l_d7a8
l_d7a1:
        mov     dptr,#0x0500
        movx    a,@dptr
        mov     r5,a
        mov     r7,#0x01
l_d7a8:
        lcall   gpio_write
l_d7ab:
        ret

        .org    0xd7ac
f_d7ac:
        clr     a
        mov     dptr,#0x08a6
        movx    @dptr,a
        mov     dptr,#0x08a8
        mov     a,#0xff
        movx    @dptr,a
        clr     a
        mov     dptr,#0x0748
        movx    @dptr,a
        mov     dptr,#0x08a7
        movx    @dptr,a
        mov     dptr,#0x08a9
        mov     a,#0xff
        movx    @dptr,a
        clr     a
        mov     dptr,#0x0749
        movx    @dptr,a
        ret

        .org    0xd7cc
f_d7cc:
        clr     a
        mov     r6,a
        mov     a,r7
        dec     a
        jz      l_d7e0
        inc     a
        jnz     l_d7e9
        mov     dptr,#0xe549
        movx    a,@dptr
        jnb     acc.5,l_d7e9
        mov     r6,#0x01
        sjmp    l_d7e9
l_d7e0:
        mov     dptr,#0xe549
        movx    a,@dptr
        jnb     acc.7,l_d7e9
        mov     r6,#0x01
l_d7e9:
        mov     r7,ar6
        ret

        .org    0xd7ec
f_d7ec:
        clr     a
        mov     r6,a
        mov     a,r7
        dec     a
        jz      l_d800
        inc     a
        jnz     l_d809
        mov     dptr,#0xe548
        movx    a,@dptr
        jnb     acc.1,l_d809
        mov     r6,#0x01
        sjmp    l_d809
l_d800:
        mov     dptr,#0xe548
        movx    a,@dptr
        jnb     acc.3,l_d809
        mov     r6,#0x01
l_d809:
        mov     r7,ar6
        ret
rx_clock_present_hw:
        clr     a
        mov     r6,a
        mov     a,r7
        dec     a
        jz      l_d820
        inc     a
        jnz     l_d829
        mov     dptr,#0xe541
        movx    a,@dptr
        jnb     acc.4,l_d829
        mov     r6,#0x01
        sjmp    l_d829
l_d820:
        mov     dptr,#0xe541
        movx    a,@dptr
        jnb     acc.6,l_d829
        mov     r6,#0x01
l_d829:
        mov     r7,ar6
        ret

        .org    0xd82c
f_d82c:
        clr     a
        mov     r6,a
        mov     a,r7
        dec     a
        jz      l_d840
        inc     a
        jnz     l_d849
        mov     dptr,#0xe549
        movx    a,@dptr
        jnb     acc.3,l_d849
        mov     r6,#0x01
        sjmp    l_d849
l_d840:
        mov     dptr,#0xe549
        movx    a,@dptr
        jnb     acc.1,l_d849
        mov     r6,#0x01
l_d849:
        mov     r7,ar6
        ret

; r6:r7ミリ秒待つ。
        .org    0xd84c
delay_ms:
        clr     a
        mov     r5,a
        mov     r4,a
l_d84f:
        clr     c
        mov     a,r5
        subb    a,r7
        mov     a,r4
        subb    a,r6
        jnc     l_d86b
        clr     a
        mov     r3,a
        mov     r2,a
l_d859:
        inc     r3
        cjne    r3,#0x00,l_d85e
        inc     r2
l_d85e:
        cjne    r2,#0x01,l_d859
        cjne    r3,#0x5e,l_d859
        inc     r5
        cjne    r5,#0x00,l_d869
        inc     r4
l_d869:
        sjmp    l_d84f
l_d86b:
        ret

        .org    0xd86c
f_d86c:
        mov     dptr,#0x050b
        mov     a,r7
        movx    @dptr,a
        inc     dptr
        mov     a,r5
        movx    @dptr,a
        clr     a
        mov     r7,a
        lcall   f_4da3
        mov     dptr,#0x050c
        movx    a,@dptr
        mov     r5,a
        mov     r7,#0x01
        lcall   f_4da3
        mov     dptr,#0x050b
        movx    a,@dptr
        mov     r7,a
        ljmp    l_3946

; モニターの終端抵抗があれば1を返す。引数r7=出力。
        .org    0xd88b
tx_has_termination:
        clr     a
        mov     r6,a
        mov     dptr,#0xe5af
        movx    a,@dptr
        mov     r5,a
        mov     a,r7
        dec     a
        jz      l_d8a1
        inc     a
        jnz     l_d8a7
        mov     a,r5
        jnb     acc.0,l_d8a7
        mov     r6,#0x01
        sjmp    l_d8a7
l_d8a1:
        mov     a,r5
        jnb     acc.4,l_d8a7
        mov     r6,#0x01
l_d8a7:
        mov     r7,ar6
        ret

        .org    0xd8aa
f_d8aa:
        mov     a,r7
        mov     dptr,#0xe370
        cjne    a,#0x01,l_d8bd
        movx    a,@dptr
        orl     a,#0x40
        movx    @dptr,a
        mov     dptr,#0xe371
        movx    a,@dptr
        orl     a,#0x40
        movx    @dptr,a
        ret
l_d8bd:
        movx    a,@dptr
        anl     a,#0xbf
        movx    @dptr,a
        mov     dptr,#0xe371
        movx    a,@dptr
        anl     a,#0xbf
        movx    @dptr,a
        ret

        .org    0xd8c9
s_d8c9:
        .db     0x0d,0x0a
        .ascii  "%.2bx %.2bx %.2bx %.2bx"
        .db     0x00
t_d8e3:
        .db     0x01
t_d8e4:
        .db     0xfe
t_d8e5:
        .db     0x00
t_d8e6:
        .db     0x00

        .org    0xd8e7
f_d8e7:
        mov     a,r7
        anl     a,#0x01
        push    ar1
        mov     b,#0x80
        mul     ab
        add     a,#0xaa
        mov     r1,a
        mov     a,#0x08
        addc    a,b
        mov     r0,ar1
        mov     r4,a
        mov     r5,#0x01
        pop     ar1
        mov     r6,#0x00
        mov     r7,#0x80
        ljmp    c51_copy

        .org    0xd905
f_d905:
        mov     r5,ar7
        mov     a,r7
        jnz     l_d914
        mov     dptr,#0xe25c
        movx    a,@dptr
        anl     a,#0xe0
        movx    @dptr,a
        orl     a,#0x1f
        movx    @dptr,a
l_d914:
        mov     a,r5
        cjne    a,#0x01,l_d922
        mov     dptr,#0xe27c
        movx    a,@dptr
        anl     a,#0xe0
        movx    @dptr,a
        orl     a,#0x1f
        movx    @dptr,a
l_d922:
        ret

        .org    0xd923
f_d923:
        clr     a
        mov     r7,a
        mov     r6,a
l_d926:
        mov     a,#0xaa
        add     a,r6
        mov     dpl,a
        clr     a
        addc    a,#0x08
        mov     dph,a
        movx    a,@dptr
        add     a,r7
        mov     r7,a
        inc     r6
        mov     a,r6
        cjne    a,#0x7f,l_d926
        mov     a,r7
        cpl     a
        inc     a
        mov     dptr,#0x0929
        movx    @dptr,a
        ret
l_d940:
        clr     a
        mov     r7,a
        mov     r6,a
l_d943:
        mov     a,#0x4a
        add     a,r6
        mov     dpl,a
        clr     a
        addc    a,#0x07
        mov     dph,a
        movx    a,@dptr
        add     a,r7
        mov     r7,a
        inc     r6
        mov     a,r6
        cjne    a,#0x7f,l_d943
        mov     a,r7
        cpl     a
        inc     a
        mov     dptr,#0x07c9
        movx    @dptr,a
        ret

        .org    0xd95d
f_d95d:
        mov     r6,ar7
        mov     a,#<tx_source
        add     a,r6
        mov     dpl,a
        clr     a
        addc    a,#>tx_source
        mov     dph,a
        movx    a,@dptr
        add     a,#<rx_scdc
        mov     dpl,a
        clr     a
        addc    a,#>rx_scdc
        mov     dph,a
        movx    a,@dptr
        anl     a,#0x02
        mov     r5,a
        ljmp    l_d2c6

        .org    0xd97a
f_d97a:
        push    ar1
        mov     a,r7
        mov     b,#0x80
        mul     ab
        add     a,#0x4a
        mov     r1,a
        mov     a,#0x07
        addc    a,b
        mov     r0,ar1
        mov     r4,a
        mov     r5,#0x01
        pop     ar1
        mov     r6,#0x00
        mov     r7,#0x80
        ljmp    c51_copy

        .org    0xd996
f_d996:
        push    ar1
        mov     a,r7
        mov     b,#0x80
        mul     ab
        add     a,#0xaa
        mov     r1,a
        mov     a,#0x09
        addc    a,b
        mov     r0,ar1
        mov     r4,a
        mov     r5,#0x01
        pop     ar1
        mov     r6,#0x00
        mov     r7,#0x80
        ljmp    c51_copy

        .org    0xd9b2
f_d9b2:
        mov     a,r7
        cjne    a,#0x01,l_d9c7
        clr     a
        mov     dptr,#0xe1fa
        movx    @dptr,a
        mov     dptr,#0xe1fc
        movx    a,@dptr
        orl     a,r5
        mov     r7,a
        movx    @dptr,a
        mov     a,r5
        cpl     a
        anl     a,r7
        movx    @dptr,a
        ret
l_d9c7:
        mov     dptr,#0xe1fa
        mov     a,#0x7f
        movx    @dptr,a
        ret

        .org    0xd9ce
f_d9ce:
        mov     a,r7
        cjne    a,#0x11,l_d9e8
        mov     dptr,#tx_source
        mov     a,#0x02
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        mov     dptr,#0x04e1
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        movx    a,@dptr
        mov     b,#0x03
        div     ab
        mov     a,b
        movx    @dptr,a
l_d9e8:
        ret

        .org    0xd9e9
f_d9e9:
        mov     dptr,#0x074d
        movx    a,@dptr
        mov     r6,a
        mov     dptr,#0x07cd
        movx    a,@dptr
        mov     r5,a
        mov     a,r6
        anl     a,r5
        mov     dptr,#0x074d
        movx    @dptr,a
        mov     a,r7
        jnz     l_da03
        movx    a,@dptr
        anl     a,#0xdf
        movx    @dptr,a
        anl     a,#0xef
        movx    @dptr,a
l_da03:
        ret

        .org    0xda04
f_da04:
        mov     dptr,#0x04eb
        mov     a,r7
        movx    @dptr,a
        movx    a,@dptr
        mov     r7,a
        mov     dptr,#0x04e0
        movx    @dptr,a
        lcall   f_de2c
        mov     dptr,#0x04eb
        movx    a,@dptr
        mov     r7,a
        lcall   f_d8aa
        clr     a
        mov     r7,a
        ljmp    l_d704

        .org    0xda1f
f_da1f:
        mov     dptr,#0xe100
        movx    a,@dptr
        lcall   f_0ce3
        mov     dptr,#0xe101
        movx    a,@dptr
        mov     dptr,#0x0001
        lcall   c51_cstoptr
        mov     dptr,#0xe102
        movx    a,@dptr
        mov     dptr,#0x0002
        ljmp    c51_cstoptr
l_da3a:
        clr     a
        mov     dptr,#0x049f
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        mov     r7,a
l_da42:
        mov     a,#0x81
        add     a,r7
        mov     dpl,a
        clr     a
        addc    a,#0x04
        mov     dph,a
        clr     a
        movx    @dptr,a
        inc     r7
        mov     a,r7
        cjne    a,#0x1e,l_da42
        ret

        .org    0xda54
f_da54:
        mov     dptr,#0x0502
        movx    a,@dptr
        mov     r7,a

        .org    0xda59
f_da59:
        mov     a,r7
        dec     a
        jz      l_da65
        inc     a
        jnz     l_da6c
        mov     dptr,#0xf206
        sjmp    l_da68
l_da65:
        mov     dptr,#0xf306
l_da68:
        movx    a,@dptr
        orl     a,#0x01
        movx    @dptr,a
l_da6c:
        ret

; デバッグ用UARTの初期設定。
        .org    0xda6d
uart_init:
        mov     scon,#0x50
        orl     tmod,#0x20
        mov     th1,#0xf9
        mov     tl1,#0xf9
        setb    tcon.6
        setb    scon.1
        setb    scon.4
        setb    scon.0
        clr     tcon.2
        setb    ie.7
        ret

        .org    0xda86
f_da86:
        clr     a
        mov     r6,a
        mov     a,r7
        dec     a
        jz      l_da96
        inc     a
        jnz     l_da9b
        mov     dptr,#0xe788
        movx    a,@dptr
        mov     r6,a
        sjmp    l_da9b
l_da96:
        mov     dptr,#0xe798
        movx    a,@dptr
        mov     r6,a
l_da9b:
        mov     r7,ar6
        ret

        .org    0xda9e
f_da9e:
        mov     a,r7
        dec     a
        jz      l_daaa
        inc     a
        jnz     l_dab4
        mov     dptr,#0xf209
        sjmp    l_daad
l_daaa:
        mov     dptr,#0xf309
l_daad:
        movx    a,@dptr
        orl     a,#0x01
        movx    @dptr,a
        anl     a,#0xfe
        movx    @dptr,a
l_dab4:
        ret

        .org    0xdab5
f_dab5:
        mov     a,r7
        dec     a
        jz      l_dac4
        inc     a
        jnz     l_dacb
        mov     dptr,#0xe760
        movx    a,@dptr
        anl     a,#0xfe
        movx    @dptr,a
        ret
l_dac4:
        mov     dptr,#0xe760
        movx    a,@dptr
        orl     a,#0x01
        movx    @dptr,a
l_dacb:
        ret

        .org    0xdacc
f_dacc:
        mov     a,r7
        dec     a
        jz      l_dadb
        inc     a
        jnz     l_dae2
        mov     dptr,#0xe760
        movx    a,@dptr
        anl     a,#0xfd
        movx    @dptr,a
        ret
l_dadb:
        mov     dptr,#0xe760
        movx    a,@dptr
        orl     a,#0x02
        movx    @dptr,a
l_dae2:
        ret

        .org    0xdae3
f_dae3:
        mov     a,r7
        dec     a
        jz      l_daf2
        inc     a
        jnz     l_daf9
        mov     dptr,#0xe760
        movx    a,@dptr
        anl     a,#0xfb
        movx    @dptr,a
        ret
l_daf2:
        mov     dptr,#0xe760
        movx    a,@dptr
        orl     a,#0x04
        movx    @dptr,a
l_daf9:
        ret

        .org    0xdafa
f_dafa:
        mov     a,r7
        dec     a
        jz      l_db09
        inc     a
        jnz     l_db10
        mov     dptr,#0xe760
        movx    a,@dptr
        anl     a,#0xf7
        movx    @dptr,a
        ret
l_db09:
        mov     dptr,#0xe760
        movx    a,@dptr
        orl     a,#0x08
        movx    @dptr,a
l_db10:
        ret

        .org    0xdb11
f_db11:
        mov     a,r7
        dec     a
        jz      l_db20
        inc     a
        jnz     l_db27
        mov     dptr,#0xf045
        movx    a,@dptr
        anl     a,#0xf7
        movx    @dptr,a
        ret
l_db20:
        mov     dptr,#0xf045
        movx    a,@dptr
        orl     a,#0x08
        movx    @dptr,a
l_db27:
        ret

        .org    0xdb28
f_db28:
        mov     a,r7
        dec     a
        jz      l_db37
        inc     a
        jnz     l_db3e
        mov     dptr,#0xf045
        movx    a,@dptr
        anl     a,#0xfb
        movx    @dptr,a
        ret
l_db37:
        mov     dptr,#0xf045
        movx    a,@dptr
        orl     a,#0x04
        movx    @dptr,a
l_db3e:
        ret

        .org    0xdb3f
f_db3f:
        mov     a,r7
        dec     a
        jz      l_db4e
        inc     a
        jnz     l_db55
        mov     dptr,#0xf045
        movx    a,@dptr
        anl     a,#0xfd
        movx    @dptr,a
        ret
l_db4e:
        mov     dptr,#0xf045
        movx    a,@dptr
        orl     a,#0x02
        movx    @dptr,a
l_db55:
        ret
l_db56:
        mov     a,r7
        dec     a
        jz      l_db65
        inc     a
        jnz     l_db6c
        mov     dptr,#0xf045
        movx    a,@dptr
        anl     a,#0xfe
        movx    @dptr,a
        ret
l_db65:
        mov     dptr,#0xf045
        movx    a,@dptr
        orl     a,#0x01
        movx    @dptr,a
l_db6c:
        ret

        .org    0xdb6d
f_db6d:
        mov     a,r7
        dec     a
        jz      l_db7c
        inc     a
        jnz     l_db83
        mov     dptr,#0xe28f
        movx    a,@dptr
        anl     a,#0xf7
        movx    @dptr,a
        ret
l_db7c:
        mov     dptr,#0xe28f
        movx    a,@dptr
        orl     a,#0x08
        movx    @dptr,a
l_db83:
        ret

        .org    0xdb84
f_db84:
        mov     a,r7
        dec     a
        jz      l_db93
        inc     a
        jnz     l_db9a
        mov     dptr,#0xe28f
        movx    a,@dptr
        anl     a,#0xfb
        movx    @dptr,a
        ret
l_db93:
        mov     dptr,#0xe28f
        movx    a,@dptr
        orl     a,#0x04
        movx    @dptr,a
l_db9a:
        ret

        .org    0xdb9b
f_db9b:
        mov     a,r7
        dec     a
        jz      l_dbaa
        inc     a
        jnz     l_dbb1
        mov     dptr,#0xe28f
        movx    a,@dptr
        anl     a,#0xfd
        movx    @dptr,a
        ret
l_dbaa:
        mov     dptr,#0xe28f
        movx    a,@dptr
        orl     a,#0x02
        movx    @dptr,a
l_dbb1:
        ret

        .org    0xdbb2
f_dbb2:
        mov     a,r7
        dec     a
        jz      l_dbc1
        inc     a
        jnz     l_dbc8
        mov     dptr,#0xe28f
        movx    a,@dptr
        anl     a,#0xfe
        movx    @dptr,a
        ret
l_dbc1:
        mov     dptr,#0xe28f
        movx    a,@dptr
        orl     a,#0x01
        movx    @dptr,a
l_dbc8:
        ret

        .org    0xdbc9
f_dbc9:
        mov     a,r7
        dec     a
        jz      l_dbd8
        inc     a
        jnz     l_dbdf
        mov     dptr,#0xe28f
        movx    a,@dptr
        anl     a,#0xef
        movx    @dptr,a
        ret
l_dbd8:
        mov     dptr,#0xe28f
        movx    a,@dptr
        orl     a,#0x10
        movx    @dptr,a
l_dbdf:
        ret

        .org    0xdbe0
f_dbe0:
        mov     a,r7
        dec     a
        jz      l_dbef
        inc     a
        jnz     l_dbf6
        mov     dptr,#0xf047
        movx    a,@dptr
        anl     a,#0xf7
        movx    @dptr,a
        ret
l_dbef:
        mov     dptr,#0xf047
        movx    a,@dptr
        orl     a,#0x08
        movx    @dptr,a
l_dbf6:
        ret

        .org    0xdbf7
f_dbf7:
        mov     a,r7
        dec     a
        jz      l_dc06
        inc     a
        jnz     l_dc0d
        mov     dptr,#0xf047
        movx    a,@dptr
        anl     a,#0xfb
        movx    @dptr,a
        ret
l_dc06:
        mov     dptr,#0xf047
        movx    a,@dptr
        orl     a,#0x04
        movx    @dptr,a
l_dc0d:
        ret

        .org    0xdc0e
f_dc0e:
        mov     a,r7
        dec     a
        jz      l_dc1d
        inc     a
        jnz     l_dc24
        mov     dptr,#0xf047
        movx    a,@dptr
        anl     a,#0xfd
        movx    @dptr,a
        ret
l_dc1d:
        mov     dptr,#0xf047
        movx    a,@dptr
        orl     a,#0x02
        movx    @dptr,a
l_dc24:
        ret

        .org    0xdc25
f_dc25:
        mov     a,r7
        dec     a
        jz      l_dc34
        inc     a
        jnz     l_dc3b
        mov     dptr,#0xf047
        movx    a,@dptr
        anl     a,#0xfe
        movx    @dptr,a
        ret
l_dc34:
        mov     dptr,#0xf047
        movx    a,@dptr
        orl     a,#0x01
        movx    @dptr,a
l_dc3b:
        ret

        .org    0xdc3c
f_dc3c:
        mov     a,r7
        dec     a
        jz      l_dc4b
        inc     a
        jnz     l_dc52
        mov     dptr,#0xe20f
        movx    a,@dptr
        anl     a,#0xfd
        movx    @dptr,a
        ret
l_dc4b:
        mov     dptr,#0xe20f
        movx    a,@dptr
        orl     a,#0x02
        movx    @dptr,a
l_dc52:
        ret

        .org    0xdc53
f_dc53:
        mov     a,r7
        dec     a
        jz      l_dc62
        inc     a
        jnz     l_dc69
        mov     dptr,#0xe20f
        movx    a,@dptr
        anl     a,#0xfe
        movx    @dptr,a
        ret
l_dc62:
        mov     dptr,#0xe20f
        movx    a,@dptr
        orl     a,#0x01
        movx    @dptr,a
l_dc69:
        ret

        .org    0xdc6a
f_dc6a:
        mov     a,r7
        dec     a
        jz      l_dc79
        inc     a
        jnz     l_dc80
        mov     dptr,#0xe7a8
        movx    a,@dptr
        anl     a,#0xfe
        movx    @dptr,a
        ret
l_dc79:
        mov     dptr,#0xe7a8
        movx    a,@dptr
        orl     a,#0x01
        movx    @dptr,a
l_dc80:
        ret

        .org    0xdc81
f_dc81:
        mov     a,r7
        dec     a
        jz      l_dc90
        inc     a
        jnz     l_dc97
        mov     dptr,#0xe7a8
        movx    a,@dptr
        anl     a,#0xfd
        movx    @dptr,a
        ret
l_dc90:
        mov     dptr,#0xe7a8
        movx    a,@dptr
        orl     a,#0x02
        movx    @dptr,a
l_dc97:
        ret

        .org    0xdc98
f_dc98:
        mov     a,r7
        dec     a
        jz      l_dca7
        inc     a
        jnz     l_dcae
        mov     dptr,#0xf000
        movx    a,@dptr
        orl     a,#0x40
        movx    @dptr,a
        ret
l_dca7:
        mov     dptr,#0xf000
        movx    a,@dptr
        anl     a,#0xbf
        movx    @dptr,a
l_dcae:
        ret

        .org    0xdcaf
f_dcaf:
        mov     a,r7
        dec     a
        jz      l_dcbe
        inc     a
        jnz     l_dcc5
        mov     dptr,#0xf000
        movx    a,@dptr
        orl     a,#0x20
        movx    @dptr,a
        ret
l_dcbe:
        mov     dptr,#0xf000
        movx    a,@dptr
        anl     a,#0xdf
        movx    @dptr,a
l_dcc5:
        ret

        .org    0xdcc6
f_dcc6:
        mov     a,r7
        dec     a
        jz      l_dcd5
        inc     a
        jnz     l_dcdc
        mov     dptr,#0xe310
        movx    a,@dptr
        anl     a,#0xbf
        movx    @dptr,a
        ret
l_dcd5:
        mov     dptr,#0xe310
        movx    a,@dptr
        orl     a,#0x40
        movx    @dptr,a
l_dcdc:
        ret

        .org    0xdcdd
f_dcdd:
        mov     a,r7
        dec     a
        jz      l_dcec
        inc     a
        jnz     l_dcf3
        mov     dptr,#0xe5c0
        movx    a,@dptr
        anl     a,#0xfe
        movx    @dptr,a
        ret
l_dcec:
        mov     dptr,#0xe5c0
        movx    a,@dptr
        orl     a,#0x01
        movx    @dptr,a
l_dcf3:
        ret

        .org    0xdcf4
f_dcf4:
        mov     a,r7
        dec     a
        jz      l_dd00
        inc     a
        jnz     l_dd0a
        mov     dptr,#0xf23c
        sjmp    l_dd03
l_dd00:
        mov     dptr,#0xf33c
l_dd03:
        movx    a,@dptr
        orl     a,#0x0a
        movx    @dptr,a
        anl     a,#0xf5
        movx    @dptr,a
l_dd0a:
        ret

        .org    0xdd0b
f_dd0b:
        mov     a,r7
        dec     a
        jz      l_dd17
        inc     a
        jnz     l_dd21
        mov     dptr,#0xe142
        sjmp    l_dd1a
l_dd17:
        mov     dptr,#0xe145
l_dd1a:
        movx    a,@dptr
        anl     a,#0xfe
        movx    @dptr,a
        orl     a,#0x01
        movx    @dptr,a
l_dd21:
        ret

        .org    0xdd22
f_dd22:
        clr     a
        mov     r7,a
        mov     r6,a
l_dd25:
        lcall   c51_cldptr
        jz      l_dd36
        inc     r7
        mov     a,r7
        jnz     l_dd2f
        inc     r6
l_dd2f:
        inc     r1
        mov     a,r1
        jnz     l_dd25
        inc     r2
        sjmp    l_dd25
l_dd36:
        ret

        .org    0xdd37
f_dd37:
        mov     a,r7
        dec     a
        jz      l_dd43
        inc     a
        jnz     l_dd4a
        mov     dptr,#0xeb02
        sjmp    l_dd46
l_dd43:
        mov     dptr,#0xee02
l_dd46:
        movx    a,@dptr
        orl     a,#0x40
        movx    @dptr,a
l_dd4a:
        ret

        .org    0xdd4b
f_dd4b:
        mov     r5,ar7
        mov     r4,ar6
        lcall   f_dd96
        mov     a,r4
        mov     r7,a
        lcall   f_d40e
        mov     r7,ar5
        lcall   f_d40e
        ljmp    f_decc

        .org    0xdd5f
f_dd5f:
        mov     a,r7
        dec     a
        jz      l_dd6c
        inc     a
        jnz     l_dd71
        mov     dptr,#0xe2f9
        mov     a,r5
        movx    @dptr,a
        ret
l_dd6c:
        mov     dptr,#0xe2fd
        mov     a,r5
        movx    @dptr,a
l_dd71:
        ret

        .org    0xdd72
f_dd72:
        clr     a
        mov     r5,a
        mov     r4,a
l_dd75:
        clr     c
        mov     a,r5
        subb    a,r7
        mov     a,r4
        subb    a,r6
        jnc     l_dd83
        inc     r5
        cjne    r5,#0x00,l_dd81
        inc     r4
l_dd81:
        sjmp    l_dd75
l_dd83:
        ret

; r6:r7マイクロ秒待つ。
        .org    0xdd84
delay_us:
        clr     a
        mov     r5,a
        mov     r4,a
l_dd87:
        clr     c
        mov     a,r5
        subb    a,r7
        mov     a,r4
        subb    a,r6
        jnc     l_dd95
        inc     r5
        cjne    r5,#0x00,l_dd93
        inc     r4
l_dd93:
        sjmp    l_dd87
l_dd95:
        ret

        .org    0xdd96
f_dd96:
        lcall   f_de8f
        lcall   f_df01
        lcall   f_de79
        lcall   f_df00
        lcall   f_de9a
        ljmp    f_de84

        .org    0xdda8
f_dda8:
        mov     a,r7
        mov     b,#0x80
        mul     ab
        add     a,#<0x0929
        mov     dpl,a
        clr     a
        addc    a,#>0x0929
        mov     dph,a
        movx    a,@dptr
        mov     r7,a
        ret

        .org    0xddb9
f_ddb9:
        mov     a,r7
        mov     b,#0x80
        mul     ab
        add     a,#<0x07c9
        mov     dpl,a
        clr     a
        addc    a,#>0x07c9
        mov     dph,a
        movx    a,@dptr
        mov     r7,a
        ret

        .org    0xddca
f_ddca:
        mov     a,r7
        cjne    a,#0x01,l_ddd5
        mov     dptr,#0xe0ee
        mov     a,#0x01
        movx    @dptr,a
        ret
l_ddd5:
        clr     a
        mov     dptr,#0xe0ee
        movx    @dptr,a
        ret

        .org    0xdddb
f_dddb:
        mov     a,r7
        mov     dptr,#0xe1f9
        cjne    a,#0x01,l_dde7
        movx    a,@dptr
        orl     a,#0x01
        movx    @dptr,a
        ret
l_dde7:
        movx    a,@dptr
        anl     a,#0xfe
        movx    @dptr,a
        ret

        .org    0xddec
f_ddec:
        mov     a,r7
        mov     dptr,#0xe370
        cjne    a,#0x01,l_ddf8
        movx    a,@dptr
        orl     a,#0x60
        movx    @dptr,a
        ret
l_ddf8:
        movx    a,@dptr
        anl     a,#0x9f
        movx    @dptr,a
        ret

        .org    0xddfd
f_ddfd:
        mov     a,r7
        mov     dptr,#0xf0b5
        jnz     l_de08
        movx    a,@dptr
        anl     a,#0xf7
        movx    @dptr,a
        ret
l_de08:
        movx    a,@dptr
        orl     a,#0x08
        movx    @dptr,a
        ret

; タイマー0の割り込みを始める。
        .org    0xde0d
timer0_init:
        orl     tmod,#0x01
        mov     th0,#0xfd
        mov     tl0,#0xf7
        setb    ie.7
        setb    ie.1
        setb    tcon.4
        ret

        .org    0xde1d
f_de1d:
        lcall   f_dd96
        mov     r7,#0x4d
        lcall   f_d40e
        lcall   f_d2f1
        lcall   f_decc
        ret

        .org    0xde2c
f_de2c:
        mov     a,r7
        mov     dptr,#0xe58a
        jnz     l_de36
        mov     a,#0x25
        movx    @dptr,a
        ret
l_de36:
        mov     a,#0x2e
        movx    @dptr,a
        ret

        .org    0xde3a
f_de3a:
        mov     a,r7
        cjne    a,#0x0d,l_de46
        mov     dptr,#0x04c6
        movx    a,@dptr
        cpl     a
        anl     a,#0x01
        movx    @dptr,a
l_de46:
        ret

        .org    0xde47
f_de47:
        mov     a,r7
        cjne    a,#0x12,l_de53
        mov     dptr,#0x04c6
        movx    a,@dptr
        cpl     a
        anl     a,#0x01
        movx    @dptr,a
l_de53:
        ret

        .org    0xde54
f_de54:
        mov     dptr,#0xe5fe
        mov     a,#0x81
        movx    @dptr,a
        mov     dptr,#0xe3b0
        mov     a,#0xaa
        movx    @dptr,a
        ret

        .org    0xde61
f_de61:
        mov     dptr,#0xf098
        movx    a,@dptr
        mov     dpl,r7
        mov     dph,#0x00
        ljmp    c51_cstoptr

        .org    0xde6d
f_de6d:
        mov     dptr,#0xe5b5
        movx    a,@dptr
        mov     r7,#0x00
        jnb     acc.3,l_de78
        mov     r7,#0x01
l_de78:
        ret

        .org    0xde79
f_de79:
        mov     dptr,#0xe3ba
        movx    a,@dptr
        orl     a,#0x20
        movx    @dptr,a
        orl     a,#0x10
        movx    @dptr,a
        ret

        .org    0xde84
f_de84:
        mov     dptr,#0xe3ba
        movx    a,@dptr
        orl     a,#0x20
        movx    @dptr,a
        anl     a,#0xef
        movx    @dptr,a
        ret

        .org    0xde8f
f_de8f:
        mov     dptr,#0xe3ba
        movx    a,@dptr
        orl     a,#0x80
        movx    @dptr,a
        orl     a,#0x40
        movx    @dptr,a
        ret

        .org    0xde9a
f_de9a:
        mov     dptr,#0xe3ba
        movx    a,@dptr
        orl     a,#0x80
        movx    @dptr,a
        anl     a,#0xbf
        movx    @dptr,a
        ret

        .org    0xdea5
f_dea5:
        mov     dptr,#0xe3ba
        movx    a,@dptr
        orl     a,#0x80
        movx    @dptr,a
        orl     a,#0x40
        movx    @dptr,a
        ret

        .org    0xdeb0
f_deb0:
        mov     a,r7
        cpl     a
        jz      l_deb9
        mov     dptr,#0xe5fd
        mov     a,r7
        movx    @dptr,a
l_deb9:
        ret

        .org    0xdeba
s_deba:
        .db     0x0d,0x0a
        .ascii  "sw=%ld"
        .db     0x00

        .org    0xdec3
f_dec3:
        mov     dptr,#0x0500
        mov     a,r7
        movx    @dptr,a
        mov     a,r5
        jnz     l_decb
l_decb:
        ret

        .org    0xdecc
f_decc:
        lcall   f_de9a
        lcall   f_de79
        ljmp    f_de8f

        .org    0xded5
f_ded5:
        clr     a
        mov     dptr,#0x0af5
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        ret

        .org    0xdedd
f_dedd:
        clr     a
        mov     dptr,#0x0aca
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        ret

        .org    0xdee5
f_dee5:
        mov     dptr,#0xe391
        mov     a,#0x44
        movx    @dptr,a
        ret

        .org    0xdeec
f_deec:
        mov     dptr,#0x04f3
        mov     a,r7
        movx    @dptr,a
        ret

        .org    0xdef2
f_def2:
        mov     dptr,#0x0928
        mov     a,r7
        movx    @dptr,a
        ret

        .org    0xdef8
f_def8:
        mov     dptr,#0x04f8
        mov     a,r7
        movx    @dptr,a
        ret

        .org    0xdefe
f_defe:
        ret

        .org    0xdeff
f_deff:
        ret

        .org    0xdf00
f_df00:
        ret

        .org    0xdf01
f_df01:
        ret

        .org    0xdf02
t_df02:
        .db     0x00,0xff,0xff,0xff,0xff,0xff,0xff,0x00,0x32,0x8d,0x00,0x01,0x01,0x00,0x00,0x00
        .db     0x08,0x1c,0x01,0x03,0x80,0x46,0x27,0x78,0xee,0x5f,0xb1,0xa2,0x57,0x4f,0xa2,0x28
        .db     0x0f,0x50,0x54,0xbf,0xef,0x80,0x71,0x4f,0x81,0x00,0x81,0xc0,0x81,0x80,0x95,0x00
        .db     0xa9,0xc0,0xb3,0x00,0x01,0x01,0x02,0x3a,0x80,0x18,0x71,0x38,0x2d,0x40,0x58,0x2c
        .db     0x45,0x00,0x50,0x1d,0x74,0x00,0x00,0x1e,0x01,0x1d,0x00,0x72,0x51,0xd0,0x1e,0x20
        .db     0x6e,0x28,0x55,0x00,0xc4,0x8e,0x21,0x00,0x00,0x1e,0x00,0x00,0x00,0xfd,0x00,0x18
        .db     0x4b,0x1e,0x87,0x0f,0x01,0x00,0x0a,0x20,0x20,0x20,0x20,0x20,0x00,0x00,0x00,0xfc
        .db     0x00,0x37,0x43,0x48,0x20,0x31,0x30,0x38,0x30,0x20,0x20,0x20,0x0a,0x20,0x02,0x82
        .db     0x02,0x03,0x2c,0xf0,0x45,0x01,0x02,0x03,0x10,0x00,0x23,0x09,0x07,0x07,0x83,0x01
        .db     0x00,0x00,0x6b,0x03,0x0c,0x00,0x20,0x00,0x00,0x1e,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x64,0x19,0x00,0x40
        .db     0x41,0x00,0x26,0x30,0x18,0x88,0x36,0x00,0x50,0x1d,0x74,0x00,0x00,0x1e,0x01,0x1d
        .db     0x00,0x72,0x51,0xd0,0x1e,0x20,0x6e,0x28,0x55,0x00,0xc4,0x8e,0x21,0x00,0x00,0x1e
        .db     0x8c,0x0a,0xd0,0x8a,0x20,0xe0,0x2d,0x10,0x10,0x3e,0x96,0x00,0xc4,0x8e,0x21,0x00
        .db     0x00,0x18,0xd5,0x09,0x80,0xa0,0x20,0xe0,0x2d,0x10,0x10,0x60,0xa2,0x00,0xc4,0x8e
        .db     0x21,0x00,0x00,0x18,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x06
        .db     0x70,0x12,0x79,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x75,0x90
t_e082:
        .db     0x00,0xff,0xff,0xff,0xff,0xff,0xff,0x00,0x32,0x8d,0x00,0x01,0x01,0x00,0x00,0x00
        .db     0x08,0x1c,0x01,0x03,0x80,0x46,0x27,0x78,0xee,0x5f,0xb1,0xa2,0x57,0x4f,0xa2,0x28
        .db     0x0f,0x50,0x54,0xbf,0xef,0x80,0x71,0x4f,0x81,0x00,0x81,0xc0,0x81,0x80,0x95,0x00
        .db     0xa9,0xc0,0xb3,0x00,0x01,0x01,0x02,0x3a,0x80,0x18,0x71,0x38,0x2d,0x40,0x58,0x2c
        .db     0x45,0x00,0x50,0x1d,0x74,0x00,0x00,0x1e,0x01,0x1d,0x00,0x72,0x51,0xd0,0x1e,0x20
        .db     0x6e,0x28,0x55,0x00,0xc4,0x8e,0x21,0x00,0x00,0x1e,0x00,0x00,0x00,0xfd,0x00,0x18
        .db     0x4b,0x1e,0x87,0x0f,0x01,0x00,0x0a,0x20,0x20,0x20,0x20,0x20,0x00,0x00,0x00,0xfc
        .db     0x00,0x37,0x43,0x48,0x20,0x31,0x30,0x38,0x30,0x20,0x20,0x20,0x0a,0x20,0x02,0x82
t_e102:
        .db     0x02,0x03,0x35,0xc4,0x48,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x35,0x09,0x7f
        .db     0x07,0x15,0x7f,0x50,0x19,0x7f,0x50,0x21,0x7f,0x50,0x29,0x7f,0x50,0x3d,0x07,0xc0
        .db     0x57,0x06,0x50,0x83,0x01,0x00,0x00,0x6a,0x03,0x0c,0x00,0x24,0x00,0x00,0x1e,0x00
        .db     0x00,0x00,0xe2,0x00,0xff,0x02,0x3a,0x80,0x18,0x71,0x38,0x2d,0x40,0x58,0x2c,0x45
        .db     0x00,0x50,0x1d,0x74,0x00,0x00,0x1e,0x02,0x3a,0x80,0x18,0x71,0x38,0x2d,0x40,0x58
        .db     0x2c,0x45,0x00,0xba,0x88,0x21,0x00,0x00,0x1e,0x02,0x3a,0x80,0x18,0x71,0x38,0x2d
        .db     0x40,0x58,0x2c,0x45,0x00,0xba,0x88,0x21,0x00,0x00,0x1e,0x02,0x3a,0x80,0x18,0x71
        .db     0x38,0x2d,0x40,0x58,0x2c,0x45,0x00,0xba,0x88,0x21,0x00,0x00,0x1e,0x00,0x00,0x23
t_e182:
        .db     0x70,0x12,0x79,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x75,0x90
        .db     0x00,0xff,0xff,0xff,0xff,0xff,0xff,0x00,0x32,0x8d,0x00,0x01,0x01,0x00,0x00,0x00
        .db     0x08,0x1c,0x01,0x03,0x80,0x46,0x27,0x78,0xee,0x5f,0xb1,0xa2,0x57,0x4f,0xa2,0x28
        .db     0x0f,0x50,0x54,0xbf,0xef,0x80,0x71,0x4f,0x81,0x00,0x81,0xc0,0x81,0x80,0x95,0x00
        .db     0xa9,0xc0,0xb3,0x00,0x01,0x01,0x02,0x3a,0x80,0x18,0x71,0x38,0x2d,0x40,0x58,0x2c
        .db     0x45,0x00,0x50,0x1d,0x74,0x00,0x00,0x1e,0x01,0x1d,0x00,0x72,0x51,0xd0,0x1e,0x20
        .db     0x6e,0x28,0x55,0x00,0xc4,0x8e,0x21,0x00,0x00,0x1e,0x00,0x00,0x00,0xfd,0x00,0x18
        .db     0x4b,0x1e,0x87,0x0f,0x01,0x00,0x0a,0x20,0x20,0x20,0x20,0x20,0x00,0x00,0x00,0xfc
        .db     0x00,0x37,0x43,0x48,0x20,0x31,0x30,0x38,0x30,0x20,0x20,0x20,0x0a,0x20,0x01,0x83
        .db     0x02,0x03,0x35,0xc4,0x48,0x10,0x1f,0x04,0x13,0x20,0x22,0x03,0x12,0x35,0x09,0x7f
        .db     0x07,0x15,0x7f,0x50,0x19,0x7f,0x50,0x21,0x7f,0x50,0x29,0x7f,0x50,0x3d,0x07,0xc0
        .db     0x57,0x06,0x50,0x83,0x01,0x00,0x00,0x6a,0x03,0x0c,0x00,0x24,0x00,0x00,0x1e,0x00
        .db     0x00,0x00,0xe2,0x00,0xff,0x02,0x3a,0x80,0x18,0x71,0x38,0x2d,0x40,0x58,0x2c,0x45
        .db     0x00,0x50,0x1d,0x74,0x00,0x00,0x1e,0x01,0x1d,0x00,0x72,0x51,0xd0,0x1e,0x20,0x6e
        .db     0x28,0x55,0x00,0xc4,0x8e,0x21,0x00,0x00,0x1e,0x01,0x1d,0x80,0x18,0x71,0x1c,0x16
        .db     0x20,0x58,0x2c,0x25,0x00,0xc4,0x8e,0x21,0x00,0x00,0x9e,0x8c,0x0a,0xd0,0x8a,0x20
        .db     0xe0,0x2d,0x10,0x10,0x3e,0x96,0x00,0x13,0x8e,0x21,0x00,0x00,0x18,0x00,0x00,0x99
        .db     0x00,0xff,0xff,0xff,0xff,0xff,0xff,0x00,0x42,0xd4,0x00,0x00,0x01,0x00,0x00,0x00
        .db     0x16,0x17,0x01,0x03,0x81,0x56,0x30,0x78,0x8a,0xa5,0x8e,0xa6,0x54,0x4a,0x9c,0x26
        .db     0x12,0x45,0x46,0xad,0xce,0x00,0x81,0x40,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01
        .db     0x01,0x01,0x01,0x01,0x01,0x01,0x04,0x74,0x00,0x30,0xf2,0x70,0x5a,0x80,0xb0,0x58
        .db     0x8a,0x00,0x56,0xe1,0x31,0x00,0x00,0x1e,0x9a,0x29,0xa0,0xd0,0x51,0x84,0x22,0x30
        .db     0x50,0x98,0x36,0x00,0x60,0xe1,0x31,0x00,0x00,0x1c,0x00,0x00,0x00,0xfd,0x00,0x32
        .db     0x4b,0x18,0x3c,0x0b,0x00,0x0a,0x20,0x20,0x20,0x20,0x20,0x20,0x00,0x00,0x00,0xfc
        .db     0x00,0x4c,0x54,0x34,0x4b,0x33,0x30,0x0a,0x20,0x20,0x20,0x20,0x20,0x20,0x01,0xa7
        .db     0x02,0x03,0x38,0x71,0x4f,0x06,0x07,0x02,0x03,0x15,0x96,0x11,0x12,0x13,0x04,0x14
        .db     0x05,0x1f,0x90,0x20,0x29,0x0f,0x7f,0x07,0x57,0x7f,0x00,0x5f,0x7f,0x00,0x83,0x7f
        .db     0x00,0x00,0x75,0x03,0x0c,0x00,0x10,0x00,0x08,0x3c,0x20,0xc0,0x68,0x01,0x02,0x03
        .db     0x00,0x41,0x4f,0xcc,0xa8,0x10,0xb8,0x10,0x8c,0x0a,0xd0,0x90,0x20,0x40,0x31,0x20
        .db     0x0c,0x40,0x55,0x00,0x56,0xe1,0x31,0x00,0x00,0x18,0x01,0x1d,0x80,0x18,0x71,0x1c
        .db     0x16,0x20,0x58,0x2c,0x25,0x00,0x56,0xe1,0x31,0x00,0x00,0x9e,0x01,0x1d,0x80,0xd0
        .db     0x72,0x1c,0x16,0x20,0x10,0x2c,0x25,0x80,0x56,0xe1,0x31,0x00,0x00,0x9e,0x01,0x1d
        .db     0x00,0xbc,0x52,0xd0,0x1e,0x20,0xb8,0x28,0x55,0x40,0x56,0xe1,0x31,0x00,0x00,0x8e
        .db     0x00,0xff,0xff,0xff,0xff,0xff,0xff,0x00,0x61,0xa4,0x4a,0x00,0x01,0x00,0x00,0x00
        .db     0x06,0x1c,0x01,0x03,0x80,0x73,0x41,0x78,0x0a,0xcf,0x74,0xa3,0x57,0x4c,0xb0,0x23
        .db     0x09,0x48,0x4c,0x21,0x08,0x00,0x81,0x80,0x45,0x40,0x61,0x40,0x95,0x00,0x01,0x01
        .db     0x01,0x01,0x01,0x01,0x01,0x01,0x08,0xe8,0x00,0x30,0xf2,0x70,0x5a,0x80,0xb0,0x58
        .db     0x8a,0x00,0xc4,0x8e,0x21,0x00,0x00,0x1e,0x66,0x21,0x50,0xb0,0x51,0x00,0x1b,0x30
        .db     0x40,0x70,0x36,0x00,0xc4,0x8e,0x21,0x00,0x00,0x1e,0x00,0x00,0x00,0xfc,0x00,0x4c
        .db     0x54,0x34,0x4b,0x36,0x30,0x43,0x34,0x32,0x30,0x0a,0x20,0x20,0x00,0x00,0x00,0xfd
        .db     0x00,0x32,0x4b,0x1e,0x50,0x17,0x00,0x0a,0x20,0x20,0x20,0x20,0x20,0x20,0x01,0x6d
        .db     0x02,0x03,0x39,0xf2,0x4f,0x01,0x03,0x04,0x05,0x07,0x90,0x12,0x13,0x14,0x16,0x1f
        .db     0x60,0x61,0x65,0x66,0x29,0x0f,0x7f,0x07,0x57,0x7f,0x00,0x5f,0x7f,0x00,0x83,0x7f
        .db     0x00,0x00,0x6e,0x03,0x0c,0x00,0x30,0x00,0xb8,0x3c,0x20,0x80,0x80,0x01,0x02,0x03
        .db     0x04,0xe3,0x0f,0x00,0x78,0xe3,0x06,0x05,0x01,0x01,0x1d,0x80,0xd0,0x72,0x1c,0x16
        .db     0x20,0x10,0x2c,0x25,0x80,0xc4,0x8e,0x21,0x00,0x00,0x9e,0x01,0x1d,0x00,0xbc,0x52
        .db     0xd0,0x1e,0x20,0xb8,0x28,0x55,0x40,0xc4,0x8e,0x21,0x00,0x00,0x1e,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0xe7
        .db     0x00,0xff,0xff,0xff,0xff,0xff,0xff,0x00,0x41,0x0c,0xfa,0x08,0x4a,0x04,0x0f,0x00
        .db     0x0a,0x1f,0x01,0x03,0x80,0x5f,0x36,0x78,0x2a,0x58,0x3d,0xa5,0x55,0x53,0x9c,0x25
        .db     0x0c,0x47,0x4a,0x00,0xef,0x00,0x00,0x01,0x00,0x01,0x00,0x01,0x81,0x80,0x00,0x01
        .db     0x00,0x01,0x00,0x01,0x01,0x01,0x08,0xe8,0x00,0x30,0xf2,0x70,0x5a,0x80,0xb0,0x58
        .db     0x8a,0x00,0x50,0x1d,0x74,0x00,0x00,0x1e,0x02,0x3a,0x80,0x18,0x71,0x38,0x2d,0x40
        .db     0x58,0x2c,0x45,0x00,0x50,0x1d,0x74,0x00,0x00,0x1e,0x00,0x00,0x00,0xfc,0x00,0x50
        .db     0x48,0x4c,0x20,0x42,0x44,0x4d,0x34,0x33,0x35,0x30,0x0a,0x20,0x00,0x00,0x00,0xfd
        .db     0x00,0x18,0x4b,0x1e,0x78,0x3c,0x00,0x0a,0x20,0x20,0x20,0x20,0x20,0x20,0x01,0xd9
        .db     0x02,0x03,0x33,0xf0,0x4c,0x90,0x04,0x03,0x1f,0x13,0x00,0x12,0x5d,0x5e,0x5f,0x60
        .db     0x61,0x23,0x09,0x07,0x07,0x83,0x01,0x00,0x00,0x6d,0x03,0x0c,0x00,0x20,0x00,0x38
        .db     0x3c,0x20,0x00,0x60,0x01,0x02,0x03,0x67,0xd8,0x5d,0xc4,0x01,0x78,0x80,0x00,0xe3
        .db     0x0f,0x00,0x0c,0x4d,0x6c,0x80,0xa0,0x70,0x70,0x3e,0x80,0x30,0x20,0x3a,0x00,0xb9
        .db     0x1f,0x32,0x00,0x00,0x1a,0x01,0x1d,0x00,0x72,0x51,0xd0,0x1e,0x20,0x6e,0x28,0x55
        .db     0x00,0xb9,0x1f,0x32,0x00,0x00,0x1e,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x04
t_e602:
        .db     0x00,0x00,0x00,0x00,0x01,0x01,0x01,0x01,0x02,0x02,0x02,0x02,0x03,0x03,0x03,0x03
        .db     0xff,0x01,0x02,0x03,0x00,0xff,0x02,0x03,0x00,0x01,0xff,0x03,0x00,0x01,0x02,0xff
t_e622:
        .db     0xff,0x01,0x02,0x03,0x00,0xff,0x02,0x03,0x00,0x01,0xff,0x03,0x00,0x01,0x02,0xff
        .db     0x00,0x00,0x00,0x00,0x01,0x01,0x01,0x01,0x02,0x02,0x02,0x02,0x03,0x03,0x03,0x03
t_e642:
        .db     0x00,0x00,0x00,0x00,0x01,0x01,0x01,0x01,0x02,0x02,0x02,0x02,0x03,0x03,0x03,0x03
        .db     0xff,0x01,0x02,0x03,0x00,0xff,0x02,0x03,0x00,0x01,0xff,0x03,0x00,0x01,0x02,0xff
t_e662:
        .db     0xff,0x01,0x02,0x03,0x00,0xff,0x02,0x03,0x00,0x01,0xff,0x03,0x00,0x01,0x02,0xff
        .db     0x00,0x00,0x00,0x00,0x01,0x01,0x01,0x01,0x02,0x02,0x02,0x02,0x03,0x03,0x03,0x03
t_e682:
        .db     0x00,0x00,0x00,0x00,0x01,0x01,0x01,0x01,0x02,0x02,0x02,0x02,0x03,0x03,0x03,0x03
        .db     0xff,0x01,0x02,0x03,0x00,0xff,0x02,0x03,0x00,0x01,0xff,0x03,0x00,0x01,0x02,0xff
t_e6a2:
        .db     0xff,0x01,0x02,0x03,0x00,0xff,0x02,0x03,0x00,0x01,0xff,0x03,0x00,0x01,0x02,0xff
        .db     0x00,0x00,0x00,0x00,0x01,0x01,0x01,0x01,0x02,0x02,0x02,0x02,0x03,0x03,0x03,0x03
t_e6c2:
        .db     0x00,0x00,0x00,0x00,0x01,0x01,0x01,0x01,0x02,0x02,0x02,0x02,0x03,0x03,0x03,0x03
        .db     0x00,0x00,0x00,0x00,0x01,0x01,0x01,0x01,0x02,0x02,0x02,0x02,0x03,0x03,0x03,0x03
t_e6e2:
        .db     0x00,0x01,0x02,0x03,0x00,0x01,0x02,0x03,0x00,0x01,0x02,0x03,0x00,0x01,0x02,0x03
        .db     0x00,0x01,0x02,0x03,0x00,0x01,0x02,0x03,0x00,0x01,0x02,0x03,0x00,0x01,0x02,0x03
t_e702:
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01
t_e722:
        .db     0x00,0x01,0x01,0x01,0x01,0x00,0x01,0x01,0x01,0x01,0x00,0x01,0x01,0x01,0x01,0x00
        .db     0x01,0x00,0x00,0x00,0x00,0x01,0x00,0x00,0x00,0x00,0x01,0x00,0x00,0x00,0x00,0x01
t_e742:
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01
t_e762:
        .db     0x00,0x01,0x01,0x01,0x01,0x00,0x01,0x01,0x01,0x01,0x00,0x01,0x01,0x01,0x01,0x00
        .db     0x01,0x00,0x00,0x00,0x00,0x01,0x00,0x00,0x00,0x00,0x01,0x00,0x00,0x00,0x00,0x01
t_e782:
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
t_e7a2:
        .db     0x00,0x00,0x00,0x00,0x01,0xff,0xff,0xff,0x01,0xff,0xff,0xff,0x01,0xff,0xff,0xff
        .db     0x01,0x01,0x01,0x01,0x00,0xff,0xff,0xff,0x00,0xff,0xff,0xff,0x00,0xff,0xff,0xff
t_e7c2:
        .db     0xff,0x01,0xff,0xff,0x00,0x00,0x00,0x00,0xff,0x01,0xff,0xff,0xff,0x01,0xff,0xff
        .db     0xff,0x00,0xff,0xff,0x01,0x01,0x01,0x01,0xff,0x00,0xff,0xff,0xff,0x00,0xff,0xff
t_e7e2:
        .db     0xff,0xff,0x01,0xff,0xff,0xff,0x01,0xff,0x00,0x00,0x00,0x00,0xff,0xff,0x01,0xff
        .db     0xff,0xff,0x00,0xff,0xff,0xff,0x00,0xff,0x01,0x01,0x01,0x01,0xff,0xff,0x00,0xff
t_e802:
        .db     0xff,0xff,0xff,0x01,0xff,0xff,0xff,0x01,0xff,0xff,0xff,0x01,0x00,0x00,0x00,0x00
        .db     0xff,0xff,0xff,0x00,0xff,0xff,0xff,0x00,0xff,0xff,0xff,0x00,0x01,0x01,0x01,0x01
t_e822:
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01
t_e842:
        .db     0x00,0x00,0x00,0x00,0x01,0x00,0x00,0x00,0x01,0x00,0x00,0x00,0x01,0x00,0x00,0x00
        .db     0x01,0x01,0x01,0x01,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
t_e862:
        .db     0x00,0x01,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x01,0x00,0x00,0x00,0x01,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x01,0x01,0x01,0x01,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
t_e882:
        .db     0x00,0x00,0x01,0x00,0x00,0x00,0x01,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x01,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x01,0x01,0x01,0x01,0x00,0x00,0x00,0x00
t_e8a2:
        .db     0x00,0x00,0x00,0x01,0x00,0x00,0x00,0x01,0x00,0x00,0x00,0x01,0x00,0x00,0x00,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x01,0x01,0x01,0x01
t_e8c2:
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01
t_e8e2:
        .db     0x01,0x01,0x01,0x01,0x00,0xff,0xff,0xff,0x00,0xff,0xff,0xff,0x00,0xff,0xff,0xff
        .db     0x00,0x00,0x00,0x00,0x01,0xff,0xff,0xff,0x01,0xff,0xff,0xff,0x01,0xff,0xff,0xff
t_e902:
        .db     0xff,0x00,0xff,0xff,0x01,0x01,0x01,0x01,0xff,0x00,0xff,0xff,0xff,0x00,0xff,0xff
        .db     0xff,0x01,0xff,0xff,0x00,0x00,0x00,0x00,0xff,0x01,0xff,0xff,0xff,0x01,0xff,0xff
t_e922:
        .db     0xff,0xff,0x00,0xff,0xff,0xff,0x00,0xff,0x01,0x01,0x01,0x01,0xff,0xff,0x00,0xff
        .db     0xff,0xff,0x01,0xff,0xff,0xff,0x01,0xff,0x00,0x00,0x00,0x00,0xff,0xff,0x01,0xff
t_e942:
        .db     0xff,0xff,0xff,0x00,0xff,0xff,0xff,0x00,0xff,0xff,0xff,0x00,0x01,0x01,0x01,0x01
        .db     0xff,0xff,0xff,0x01,0xff,0xff,0xff,0x01,0xff,0xff,0xff,0x01,0x00,0x00,0x00,0x00
t_e962:
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x00,0x01,0x01,0x01,0x01,0x00,0x01,0x01,0x01,0x01,0x00,0x01,0x01,0x01,0x01,0x00
t_e982:
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        .db     0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01
t_e9a2:
        .db     0x00,0x01,0x01,0x01,0x01,0x00,0x01,0x01,0x01,0x01,0x00,0x01,0x01,0x01,0x01,0x00
        .db     0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
t_e9c2:
        .db     0x00,0x01,0x01,0x01,0x01,0x00,0x01,0x01,0x01,0x01,0x00,0x01,0x01,0x01,0x01,0x00
        .db     0x01,0x00,0x00,0x00,0x00,0x01,0x00,0x00,0x00,0x00,0x01,0x00,0x00,0x00,0x00,0x01
t_e9e2:
        .db     0x00,0x00,0x00,0x00,0x01,0xff,0xff,0xff,0x01,0xff,0xff,0xff,0x01,0xff,0xff,0xff
        .db     0x01,0x01,0x01,0x01,0x00,0xff,0xff,0xff,0x00,0xff,0xff,0xff,0x00,0xff,0xff,0xff
t_ea02:
        .db     0xff,0x01,0xff,0xff,0x00,0x00,0x00,0x00,0xff,0x01,0xff,0xff,0xff,0x01,0xff,0xff
        .db     0xff,0x00,0xff,0xff,0x01,0x01,0x01,0x01,0xff,0x00,0xff,0xff,0xff,0x00,0xff,0xff
t_ea22:
        .db     0xff,0xff,0x01,0xff,0xff,0xff,0x01,0xff,0x00,0x00,0x00,0x00,0xff,0xff,0x01,0xff
        .db     0xff,0xff,0x00,0xff,0xff,0xff,0x00,0xff,0x01,0x01,0x01,0x01,0xff,0xff,0x00,0xff
t_ea42:
        .db     0xff,0xff,0xff,0x01,0xff,0xff,0xff,0x01,0xff,0xff,0xff,0x01,0x00,0x00,0x00,0x00
        .db     0xff,0xff,0xff,0x00,0xff,0xff,0xff,0x00,0xff,0xff,0xff,0x00,0x01,0x01,0x01,0x01
t_ea62:
        .db     0x02,0x3a,0x80,0x18,0x71,0x38,0x2d,0x40,0x58,0x2c,0x45,0x00,0x72,0x10,0x53,0x00
        .db     0x00,0x1e

; 電源を入れてから映像が一度も出ず、クロックがない状態が約60秒続いたら、1回だけHPDを下げて、PCにEDIDを読み直させる。
; くり返すと、PCのBIOSがモニターを探す瞬間に当たりやすくなる。引数a=rx_detectの戻り値(0か3)。
        .org    0xea80
rx_idle_count:
        jz      l_idle_end
        mov     dptr,#rx_idle
        movx    a,@dptr
        cjne    a,#0x0b,l_idle_inc      ; 0x0b=もうつなぎ直さない
        ret
l_idle_inc:
        inc     dptr
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        jnz     l_idle_end
        mov     dptr,#rx_idle
        movx    a,@dptr
        inc     a
        movx    @dptr,a
        cjne    a,#0x0b,l_idle_end      ; 11×256回。1回は約22ms
        ljmp    l_6908
l_idle_end:
        ret

; HPDを下げ終わったときに呼ぶ。PCの電源が切れていれば、次の電源投入でまたつなぎ直せるようにする。
rx_idle_rearm:
        push    acc
        lcall   rx_has_5v
        mov     a,r7
        jnz     l_rearm_end
        mov     dptr,#rx_idle
        movx    @dptr,a
        inc     dptr
        movx    @dptr,a
        mov     dptr,#low_done
        movx    @dptr,a
l_rearm_end:
        mov     dptr,#0x04ea
        movx    a,@dptr
        mov     r7,a
        pop     acc
        ljmp    f_000e

; 映像を確定したときに呼ぶ。このあと信号が消えるのは画面の休止か再起動なので、つなぎ直さない。
rx_idle_video:
        mov     dptr,#rx_idle
        mov     a,#0x0b
        movx    @dptr,a
        lcall   low_restart
        ljmp    rx_start_outputs

low_restart:
        mov     dptr,#tick+1
        movx    a,@dptr
        mov     dptr,#low_from
        movx    @dptr,a
        ret

; 映像がある間に呼ぶ。EDIDを読めなかったPCは1024x768などを出し続けるので、約3分続いたら1回だけつなぎ直す。
rx_watch_mode:
        lcall   rx_check_loss
        mov     dptr,#0x04ea
        movx    a,@dptr
        add     a,#<rx_state
        mov     dpl,a
        clr     a
        addc    a,#>rx_state
        mov     dph,a
        movx    a,@dptr
        cjne    a,#0x03,l_watch_end
        mov     dptr,#0xe696            ; 出力1の有効ライン数
        movx    a,@dptr
        mov     r6,a
        inc     dptr
        movx    a,@dptr
        orl     a,r6
        jz      l_watch_end             ; まだ測れていない
        mov     a,r6
        anl     a,#0xfc
        jz      l_watch_low             ; 1024ライン未満
        clr     a
        mov     dptr,#low_done
        movx    @dptr,a
        sjmp    low_restart
l_watch_low:
        mov     dptr,#low_done
        movx    a,@dptr
        jnz     l_watch_end
        mov     dptr,#low_from
        movx    a,@dptr
        mov     r6,a
        mov     dptr,#tick+1
        movx    a,@dptr
        clr     c
        subb    a,r6
        clr     c
        subb    a,#0x0b
        jc      l_watch_end
        mov     dptr,#low_done
        mov     a,#0x01
        movx    @dptr,a
        ljmp    l_6908
l_watch_end:
        ret

; KVMが取り込めないモードを、PCに見せるEDIDから外してから書く。引数はedid_writeと同じ。
; 外すのは、ピクセルクロックが約250MHz以上の詳細タイミングと、100Hz以上のVIC。
; 1つ目の詳細タイミングは必須なので、モニターの推奨が高リフレッシュレートなら外せない。
edid_limit:
        push    ar7
        push    ar5
        push    ar3
        push    ar2
        push    ar1
        mov     r0,#72
        lcall   edid_limit_dtds
        lcall   edid_checksum
        mov     r0,#126
        lcall   edid_at
        jz      l_limit_end             ; 拡張ブロックなし
        mov     a,r1
        add     a,#0x80
        mov     r1,a
        clr     a
        addc    a,r2
        mov     r2,a
        mov     r0,#0
        lcall   edid_at
        cjne    a,#0x02,l_limit_end     ; CTA-861以外は触らない
        mov     r0,#2
        lcall   edid_at
        mov     r7,a                    ; 詳細タイミングの始まり
        jz      l_limit_sum
        mov     r0,a
        lcall   edid_limit_dtds
        mov     r0,#4
l_limit_block:
        mov     a,r0
        clr     c
        subb    a,r7
        jnc     l_limit_sum
        lcall   edid_at
        mov     r5,a
        anl     a,#0x1f
        mov     r6,a                    ; 中身の長さ
        inc     r0
        jz      l_limit_block
        mov     a,r5
        anl     a,#0xe0
        cjne    a,#0x40,l_limit_skip    ; 映像のブロックだけを見る
l_limit_vic:
        lcall   edid_at
        lcall   vic_is_fast
        jnc     l_limit_next
        mov     a,#0x10                 ; 1080p60に置き換える
        movx    @dptr,a
l_limit_next:
        inc     r0
        djnz    r6,l_limit_vic
        sjmp    l_limit_block
l_limit_skip:
        mov     a,r0
        add     a,r6
        mov     r0,a
        sjmp    l_limit_block
l_limit_sum:
        lcall   edid_checksum
l_limit_end:
        pop     ar1
        pop     ar2
        pop     ar3
        pop     ar5
        pop     ar7
        ljmp    edid_write

; VICが40〜59、63、64ならキャリーを立てる。
vic_is_fast:
        anl     a,#0x7f
        cjne    a,#63,l_vic_64
        setb    c
        ret
l_vic_64:
        cjne    a,#64,l_vic_range
        setb    c
        ret
l_vic_range:
        clr     c
        subb    a,#40
        jc      l_vic_no
        subb    a,#20
        ret
l_vic_no:
        clr     c
        ret

; ブロックr2:r1のr0バイト目を読む。dptrはその番地になる。
edid_at:
        mov     a,r1
        add     a,r0
        mov     dpl,a
        clr     a
        addc    a,r2
        mov     dph,a
        movx    a,@dptr
        ret

; r0バイト目から後ろの詳細タイミングを調べ、速すぎるものを空の記述子に変える。
edid_limit_dtds:
        mov     a,r0
        clr     c
        subb    a,#109
        jnc     l_dtds_end
        inc     r0
        lcall   edid_at
        dec     r0
        clr     c
        subb    a,#0x62                 ; 0x6200×10kHz=約250MHz
        jc      l_dtds_next
        lcall   edid_at
        mov     r6,#18
l_dtds_clear:
        clr     a
        cjne    r6,#15,l_dtds_store
        mov     a,#0x10                 ; 4バイト目の0x10が、空の記述子を表す
l_dtds_store:
        movx    @dptr,a
        inc     dptr
        djnz    r6,l_dtds_clear
l_dtds_next:
        mov     a,r0
        add     a,#18
        mov     r0,a
        sjmp    edid_limit_dtds
l_dtds_end:
        ret

edid_checksum:
        mov     r0,#0
        lcall   edid_at
        mov     r5,#0
        mov     r6,#127
l_sum_next:
        movx    a,@dptr
        add     a,r5
        mov     r5,a
        inc     dptr
        djnz    r6,l_sum_next
        clr     c
        clr     a
        subb    a,r5
        movx    @dptr,a
        ret
