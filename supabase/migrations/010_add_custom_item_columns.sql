-- Migration: Add custom item fields to shop_items table

ALTER TABLE public.shop_items
ADD COLUMN IF NOT EXISTS is_custom BOOLEAN DEFAULT FALSE,
ADD COLUMN IF NOT EXISTS custom_svg_url TEXT DEFAULT NULL,
ADD COLUMN IF NOT EXISTS layer_priority INTEGER DEFAULT 2;

-- Comment on columns for documentation
COMMENT ON COLUMN public.shop_items.is_custom IS 'Flag indicating whether this item is a custom SVG overlay instead of a standard DiceBear variant';
COMMENT ON COLUMN public.shop_items.custom_svg_url IS 'Public storage URL or path for the custom 280x280 SVG asset';
COMMENT ON COLUMN public.shop_items.layer_priority IS 'Z-index layering priority (0=Background, 1=Back Hair, 2=Base Body, 3=Clothing, 4=Mouth/Beard, 5=Eyes, 6=Glasses, 7=Headwear, 8=Foreground)';
