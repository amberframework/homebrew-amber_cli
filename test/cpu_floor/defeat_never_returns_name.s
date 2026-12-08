# never_returns.s with a NoReturn function that does return: the name proves nothing by
# itself, so the code after the call is reached without the processor check.
# check_cpu_floor.rb must fail it.
        .text
        .globl  main
main:
        pushq   %rbx
        movl    $1, %eax
        xorl    %ecx, %ecx
        cpuid
        notl    %ecx
        testl   $0x80200, %ecx
        sete    has_ssse3_sse41(%rip)
        testl   %edi, %edi
        je      1f
        cmpb    $1, has_ssse3_sse41(%rip)
        jne     3f
        jmp     2f
1:
        call    "*raise<Fixture::Error>:NoReturn"
2:
        pshufb  %xmm1, %xmm0
3:
        popq    %rbx
        xorl    %eax, %eax
        ret

"*raise<Fixture::Error>:NoReturn":
        testl   %edi, %edi
        jne     4f
        ret
4:
        pause
        jmp     4b

        .bss
has_ssse3_sse41:
        .byte   0
