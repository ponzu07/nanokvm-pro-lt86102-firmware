; 8051の全命令。instructions.binは、これをSDCCで組み立てた結果。
        .area   CODE (ABS,CODE)
        .org    0x0100
top:
l0:
        nop
l1:
        ljmp    0x2345
l2:
        rr      a
l3:
        inc     a
l4:
        inc     0x3c
l5:
        inc     @r0
l6:
        inc     @r1
l7:
        inc     r0
l8:
        inc     r1
l9:
        inc     r2
l10:
        inc     r3
l11:
        inc     r4
l12:
        inc     r5
l13:
        inc     r6
l14:
        inc     r7
l15:
        inc     dptr
l16:
        jbc     acc.3,l16
l17:
        lcall   0x2345
l18:
        rrc     a
l19:
        dec     a
l20:
        dec     0x3c
l21:
        dec     @r0
l22:
        dec     @r1
l23:
        dec     r0
l24:
        dec     r1
l25:
        dec     r2
l26:
        dec     r3
l27:
        dec     r4
l28:
        dec     r5
l29:
        dec     r6
l30:
        dec     r7
l31:
        jb      acc.3,l31
l32:
        ret
l33:
        rl      a
l34:
        add     a,#0x5a
l35:
        add     a,0x3c
l36:
        add     a,@r0
l37:
        add     a,@r1
l38:
        add     a,r0
l39:
        add     a,r1
l40:
        add     a,r2
l41:
        add     a,r3
l42:
        add     a,r4
l43:
        add     a,r5
l44:
        add     a,r6
l45:
        add     a,r7
l46:
        jnb     acc.3,l46
l47:
        reti
l48:
        rlc     a
l49:
        addc    a,#0x5a
l50:
        addc    a,0x3c
l51:
        addc    a,@r0
l52:
        addc    a,@r1
l53:
        addc    a,r0
l54:
        addc    a,r1
l55:
        addc    a,r2
l56:
        addc    a,r3
l57:
        addc    a,r4
l58:
        addc    a,r5
l59:
        addc    a,r6
l60:
        addc    a,r7
l61:
        jc      l61
l62:
        orl     0x3c,a
l63:
        orl     0x3c,#0x5a
l64:
        orl     a,#0x5a
l65:
        orl     a,0x3c
l66:
        orl     a,@r0
l67:
        orl     a,@r1
l68:
        orl     a,r0
l69:
        orl     a,r1
l70:
        orl     a,r2
l71:
        orl     a,r3
l72:
        orl     a,r4
l73:
        orl     a,r5
l74:
        orl     a,r6
l75:
        orl     a,r7
l76:
        orl     c,acc.3
l77:
        orl     c,/psw.7
l78:
        jnc     l78
l79:
        anl     0x3c,a
l80:
        anl     0x3c,#0x5a
l81:
        anl     a,#0x5a
l82:
        anl     a,0x3c
l83:
        anl     a,@r0
l84:
        anl     a,@r1
l85:
        anl     a,r0
l86:
        anl     a,r1
l87:
        anl     a,r2
l88:
        anl     a,r3
l89:
        anl     a,r4
l90:
        anl     a,r5
l91:
        anl     a,r6
l92:
        anl     a,r7
l93:
        anl     c,acc.3
l94:
        anl     c,/psw.7
l95:
        jz      l95
l96:
        xrl     0x3c,a
l97:
        xrl     0x3c,#0x5a
l98:
        xrl     a,#0x5a
l99:
        xrl     a,0x3c
l100:
        xrl     a,@r0
l101:
        xrl     a,@r1
l102:
        xrl     a,r0
l103:
        xrl     a,r1
l104:
        xrl     a,r2
l105:
        xrl     a,r3
l106:
        xrl     a,r4
l107:
        xrl     a,r5
l108:
        xrl     a,r6
l109:
        xrl     a,r7
l110:
        jnz     l110
l111:
        jmp     @a+dptr
l112:
        mov     a,#0x5a
l113:
        mov     0x3c,#0x5a
l114:
        mov     @r0,#0x5a
l115:
        mov     @r1,#0x5a
l116:
        mov     r0,#0x5a
l117:
        mov     r1,#0x5a
l118:
        mov     r2,#0x5a
l119:
        mov     r3,#0x5a
l120:
        mov     r4,#0x5a
l121:
        mov     r5,#0x5a
l122:
        mov     r6,#0x5a
l123:
        mov     r7,#0x5a
l124:
        mov     0x3c,b
l125:
        mov     0x3c,@r0
l126:
        mov     0x3c,@r1
l127:
        mov     0x3c,r0
l128:
        mov     0x3c,r1
l129:
        mov     0x3c,r2
l130:
        mov     0x3c,r3
l131:
        mov     0x3c,r4
l132:
        mov     0x3c,r5
l133:
        mov     0x3c,r6
l134:
        mov     0x3c,r7
l135:
        mov     dptr,#0x1234
l136:
        mov     acc.3,c
l137:
        mov     c,acc.3
l138:
        mov     @r0,0x3c
l139:
        mov     @r1,0x3c
l140:
        mov     r0,0x3c
l141:
        mov     r1,0x3c
l142:
        mov     r2,0x3c
l143:
        mov     r3,0x3c
l144:
        mov     r4,0x3c
l145:
        mov     r5,0x3c
l146:
        mov     r6,0x3c
l147:
        mov     r7,0x3c
l148:
        mov     a,0x3c
l149:
        mov     a,@r0
l150:
        mov     a,@r1
l151:
        mov     a,r0
l152:
        mov     a,r1
l153:
        mov     a,r2
l154:
        mov     a,r3
l155:
        mov     a,r4
l156:
        mov     a,r5
l157:
        mov     a,r6
l158:
        mov     a,r7
l159:
        mov     0x3c,a
l160:
        mov     @r0,a
l161:
        mov     @r1,a
l162:
        mov     r0,a
l163:
        mov     r1,a
l164:
        mov     r2,a
l165:
        mov     r3,a
l166:
        mov     r4,a
l167:
        mov     r5,a
l168:
        mov     r6,a
l169:
        mov     r7,a
l170:
        sjmp    l170
l171:
        movc    a,@a+pc
l172:
        movc    a,@a+dptr
l173:
        div     ab
l174:
        subb    a,#0x5a
l175:
        subb    a,0x3c
l176:
        subb    a,@r0
l177:
        subb    a,@r1
l178:
        subb    a,r0
l179:
        subb    a,r1
l180:
        subb    a,r2
l181:
        subb    a,r3
l182:
        subb    a,r4
l183:
        subb    a,r5
l184:
        subb    a,r6
l185:
        subb    a,r7
l186:
        mul     ab
l187:
        cpl     acc.3
l188:
        cpl     c
l189:
        cpl     a
l190:
        cjne    a,#0x5a,l190
l191:
        cjne    a,0x3c,l191
l192:
        cjne    @r0,#0x5a,l192
l193:
        cjne    @r1,#0x5a,l193
l194:
        cjne    r0,#0x5a,l194
l195:
        cjne    r1,#0x5a,l195
l196:
        cjne    r2,#0x5a,l196
l197:
        cjne    r3,#0x5a,l197
l198:
        cjne    r4,#0x5a,l198
l199:
        cjne    r5,#0x5a,l199
l200:
        cjne    r6,#0x5a,l200
l201:
        cjne    r7,#0x5a,l201
l202:
        push    0x3c
l203:
        clr     acc.3
l204:
        clr     c
l205:
        clr     a
l206:
        swap    a
l207:
        xch     a,0x3c
l208:
        xch     a,@r0
l209:
        xch     a,@r1
l210:
        xch     a,r0
l211:
        xch     a,r1
l212:
        xch     a,r2
l213:
        xch     a,r3
l214:
        xch     a,r4
l215:
        xch     a,r5
l216:
        xch     a,r6
l217:
        xch     a,r7
l218:
        pop     0x3c
l219:
        setb    acc.3
l220:
        setb    c
l221:
        da      a
l222:
        djnz    0x3c,l222
l223:
        djnz    r0,l223
l224:
        djnz    r1,l224
l225:
        djnz    r2,l225
l226:
        djnz    r3,l226
l227:
        djnz    r4,l227
l228:
        djnz    r5,l228
l229:
        djnz    r6,l229
l230:
        djnz    r7,l230
l231:
        xchd    a,@r0
l232:
        xchd    a,@r1
l233:
        movx    a,@dptr
l234:
        movx    a,@r0
l235:
        movx    a,@r1
l236:
        movx    @dptr,a
l237:
        movx    @r0,a
l238:
        movx    @r1,a
l239:
        ajmp    top
l240:
        acall   top
