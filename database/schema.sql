
-- =====================================================
-- SISTEMA DE ESTOQUE PARA FARMÁCIA
-- Banco de dados: Supabase / PostgreSQL
-- =====================================================

-- 1. TABELA DE PRODUTOS

CREATE TABLE IF NOT EXISTS public.products (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),

    user_id UUID NOT NULL
        REFERENCES auth.users(id) ON DELETE CASCADE,

    name TEXT NOT NULL,
    active_ingredient TEXT,
    category TEXT,
    manufacturer TEXT,
    barcode TEXT,
    batch TEXT,
    expiration_date DATE,

    quantity INTEGER NOT NULL DEFAULT 0
        CHECK (quantity >= 0),

    price NUMERIC(12, 2) NOT NULL DEFAULT 0
        CHECK (price >= 0),

    location TEXT,

    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    -- Necessário para a chave estrangeira composta
    UNIQUE (id, user_id)
);


-- 2. TABELA DE MOVIMENTAÇÕES

CREATE TABLE IF NOT EXISTS public.stock_movements (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),

    user_id UUID NOT NULL
        REFERENCES auth.users(id) ON DELETE CASCADE,

    product_id UUID NOT NULL,

    type TEXT NOT NULL
        CHECK (type IN ('entrada', 'saida')),

    quantity INTEGER NOT NULL
        CHECK (quantity > 0),

    description TEXT,

    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    -- Garante que o produto pertence ao mesmo usuário
    FOREIGN KEY (product_id, user_id)
        REFERENCES public.products(id, user_id)
        ON DELETE CASCADE
);


-- 3. ÍNDICES

CREATE INDEX IF NOT EXISTS idx_products_user
ON public.products(user_id);

CREATE INDEX IF NOT EXISTS idx_products_name
ON public.products(name);

CREATE INDEX IF NOT EXISTS idx_movements_user
ON public.stock_movements(user_id);

CREATE INDEX IF NOT EXISTS idx_movements_product
ON public.stock_movements(product_id);

CREATE INDEX IF NOT EXISTS idx_movements_date
ON public.stock_movements(created_at DESC);


-- 4. ATIVAR ROW LEVEL SECURITY

ALTER TABLE public.products
ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.stock_movements
ENABLE ROW LEVEL SECURITY;


-- 5. POLÍTICAS DA TABELA DE PRODUTOS

CREATE POLICY "Usuário consulta seus produtos"
ON public.products
FOR SELECT
TO authenticated
USING (auth.uid() = user_id);

CREATE POLICY "Usuário cadastra seus produtos"
ON public.products
FOR INSERT
TO authenticated
WITH CHECK (auth.uid() = user_id);

CREATE POLICY "Usuário atualiza seus produtos"
ON public.products
FOR UPDATE
TO authenticated
USING (auth.uid() = user_id)
WITH CHECK (auth.uid() = user_id);

CREATE POLICY "Usuário exclui seus produtos"
ON public.products
FOR DELETE
TO authenticated
USING (auth.uid() = user_id);


-- 6. POLÍTICAS DA TABELA DE MOVIMENTAÇÕES

CREATE POLICY "Usuário consulta seu histórico"
ON public.stock_movements
FOR SELECT
TO authenticated
USING (auth.uid() = user_id);

-- As operações de INSERT, UPDATE e DELETE
-- serão realizadas exclusivamente pela função SQL
-- controlada abaixo.


-- 7. FUNÇÃO PARA REGISTRAR MOVIMENTAÇÕES
--
-- A função executa atualização do estoque e gravação
-- do histórico na mesma transação.
--
-- SECURITY DEFINER permite executar as operações
-- internas com privilégios do proprietário da função.
-- Por isso, a função valida explicitamente auth.uid().

CREATE OR REPLACE FUNCTION public.register_stock_movement(
    p_product_id UUID,
    p_type TEXT,
    p_quantity INTEGER,
    p_description TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_user_id UUID;
    v_product public.products%ROWTYPE;
    v_new_quantity INTEGER;
    v_movement_id UUID;
BEGIN

    -- Identifica o usuário autenticado
    v_user_id := auth.uid();

    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Usuário não autenticado';
    END IF;

    -- Validação dos parâmetros
    IF p_type NOT IN ('entrada', 'saida') THEN
        RAISE EXCEPTION 'Tipo de movimentação inválido';
    END IF;

    IF p_quantity IS NULL OR p_quantity <= 0 THEN
        RAISE EXCEPTION 'A quantidade deve ser maior que zero';
    END IF;

    -- Bloqueia a linha para impedir operações simultâneas
    SELECT *
    INTO v_product
    FROM public.products
    WHERE id = p_product_id
      AND user_id = v_user_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Produto não encontrado';
    END IF;

    -- Calcula o novo estoque
    IF p_type = 'entrada' THEN

        v_new_quantity := v_product.quantity + p_quantity;

    ELSE

        IF v_product.quantity < p_quantity THEN
            RAISE EXCEPTION 'Estoque insuficiente';
        END IF;

        v_new_quantity := v_product.quantity - p_quantity;

    END IF;

    -- Atualiza a quantidade
    UPDATE public.products
    SET quantity = v_new_quantity
    WHERE id = p_product_id
      AND user_id = v_user_id;

    -- Registra o histórico
    INSERT INTO public.stock_movements (
        user_id,
        product_id,
        type,
        quantity,
        description
    )
    VALUES (
        v_user_id,
        p_product_id,
        p_type,
        p_quantity,
        p_description
    )
    RETURNING id INTO v_movement_id;

    -- Retorna o resultado
    RETURN jsonb_build_object(
        'success', true,
        'movement_id', v_movement_id,
        'new_quantity', v_new_quantity
    );

END;
$$;


-- 8. PERMISSÕES DA FUNÇÃO

REVOKE ALL ON FUNCTION public.register_stock_movement(
    UUID, TEXT, INTEGER, TEXT
) FROM PUBLIC;

GRANT EXECUTE ON FUNCTION public.register_stock_movement(
    UUID, TEXT, INTEGER, TEXT
) TO authenticated;


-- 9. PERMISSÕES DAS TABELAS

GRANT SELECT, INSERT, UPDATE, DELETE
ON public.products TO authenticated;

GRANT SELECT
ON public.stock_movements TO authenticated;

-- Impede alterações diretas no histórico.
REVOKE INSERT, UPDATE, DELETE
ON public.stock_movements FROM authenticated;
