import React, { useEffect, useState } from 'react';
import * as Dialog from '@radix-ui/react-dialog';
import { Slot } from '@radix-ui/react-slot';
import {
  autoUpdate,
  flip,
  offset,
  shift,
  useFloating,
  useFocus,
  useHover,
  useInteractions,
  useRole,
} from '@floating-ui/react';
import {
  DndContext,
  KeyboardSensor,
  PointerSensor,
  closestCenter,
  useSensor,
  useSensors,
} from '@dnd-kit/core';
import {
  SortableContext,
  arrayMove,
  sortableKeyboardCoordinates,
  useSortable,
  verticalListSortingStrategy,
} from '@dnd-kit/sortable';
import { CSS } from '@dnd-kit/utilities';
import { ArrowUpRight, CircleHelp, GripVertical, LayoutGrid, X } from 'lucide-react';
import {
  MotionConfig,
  motion,
  useMotionValue,
  useMotionValueEvent,
  useReducedMotion,
  useSpring,
} from 'motion/react';
import { Toaster, toast } from 'sonner';
import { Bar, BarChart, ResponsiveContainer, Tooltip, XAxis, YAxis } from 'recharts';
import tokens from './tokens.json';

const accent = tokens.global.color.acc.$value;
const routes = [
  'empty',
  'journal',
  'home',
  'record',
  'addPhoto',
  'encounters',
  'looks',
  'friends',
  'me',
];

// Simplified Slot-based shadcn/ui button and Magic UI number ticker. See NOTICE.md.
const Button = React.forwardRef(({ asChild = false, ...props }, ref) => {
  const Tag = asChild ? Slot : 'button';
  return (
    <Tag
      ref={ref}
      className="inline-flex min-h-11 items-center justify-center gap-2 rounded-xl bg-white/10 px-4 text-sm font-medium transition-colors hover:bg-white/20 disabled:opacity-50"
      {...props}
    />
  );
});
function Count({ value }) {
  const count = useMotionValue(0);
  const spring = useSpring(count, { damping: 32, stiffness: 265 });
  const [display, set] = useState(0);
  const reduce = useReducedMotion();
  useMotionValueEvent(spring, 'change', (v) => set(Math.round(v)));
  useEffect(() => {
    count.set(value);
  }, [count, value]);
  return <span className="tabular-nums">{reduce ? value : display}</span>;
}
function Hint() {
  const [show, set] = useState(false);
  const { refs, floatingStyles, context } = useFloating({
    open: show,
    onOpenChange: set,
    whileElementsMounted: autoUpdate,
    middleware: [offset(8), flip(), shift({ padding: 12 })],
  });
  const { getReferenceProps, getFloatingProps } = useInteractions([
    useHover(context),
    useFocus(context),
    useRole(context, { role: 'tooltip' }),
  ]);
  return (
    <>
      <button
        {...getReferenceProps()}
        className="grid size-11 place-items-center"
        ref={refs.setReference}
        aria-label="順番の変更方法"
      >
        <CircleHelp size={19} />
      </button>
      {show && (
        <div
          ref={refs.setFloating}
          style={floatingStyles}
          {...getFloatingProps()}
          className="z-10 max-w-60 rounded-lg bg-white px-4 py-3 text-sm text-black"
        >
          左のつまみをドラッグするか、スペースキーで選択して上下キーで並べ替えます。
        </div>
      )}
    </>
  );
}
function Step({ id, title, selected, choose }) {
  const { attributes, listeners, setNodeRef, transform, transition } = useSortable({ id });
  return (
    <li
      ref={setNodeRef}
      style={{ transform: CSS.Transform.toString(transform), transition }}
      className={'flex items-center rounded-xl ' + (selected ? 'bg-white/10' : '')}
    >
      <button
        type="button"
        className="grid size-11 touch-none place-items-center text-neutral-400"
        {...attributes}
        {...listeners}
        aria-label={title + 'を移動'}
      >
        <GripVertical size={17} />
      </button>
      <button
        onClick={() => choose(id)}
        className="flex min-h-12 flex-1 items-center justify-between pr-4 text-left text-sm"
        aria-current={selected ? 'page' : undefined}
      >
        {title}
        {selected && <i className="size-2 rounded-full" style={{ background: accent }} />}
      </button>
    </li>
  );
}
function Review({ start }) {
  const [entries, setEntries] = useState([]);
  const [key, choose] = useState(start);
  const [order, setOrder] = useState(routes);
  const [open, setOpen] = useState(false);
  const sensors = useSensors(
    useSensor(PointerSensor),
    useSensor(KeyboardSensor, { coordinateGetter: sortableKeyboardCoordinates }),
  );
  function loaded(event) {
    const list = event.currentTarget.contentDocument.querySelector('#links');
    let group;
    const entries = [];
    for (const node of list.children) {
      if (node.tagName === 'B') group = node.textContent;
      else entries.push({ id: node.dataset.do.split(':')[1], name: node.lastChild.textContent, group });
    }
    setEntries(entries);
  }
  const groups = [...new Set(entries.map((x) => x.group))].map((group) => ({
    group,
    count: entries.filter((x) => x.group === group).length,
  }));
  const title = (id) => entries.find((x) => x.id === id)?.name || id;
  return (
    <MotionConfig reducedMotion="user">
      <div
        lang="ja"
        className="mx-auto flex max-w-5xl flex-wrap justify-center gap-8 p-3 md:gap-14 md:p-8"
      >
        <section className="w-full max-w-80">
          <div className="flex items-center justify-between">
            <img width="138" alt="Walkshake" src="/ui/brand/walkshake.svg" />
            <Button asChild>
              <a target="_blank" rel="noreferrer" href={'/ui/index.html#' + key}>
                別で開く
                <ArrowUpRight size={16} />
              </a>
            </Button>
          </div>
          <motion.h1
            key={key}
            initial={{ opacity: 0 }}
            animate={{ opacity: 1 }}
            transition={{ duration: 0.16 }}
            className="mt-8 text-xl font-semibold"
          >
            {title(key)}
          </motion.h1>
          <div className="mb-3 mt-5 flex items-center justify-between">
            <h2 className="text-sm text-neutral-400">確認する順番</h2>
            <Hint />
          </div>
          <DndContext
            sensors={sensors}
            collisionDetection={closestCenter}
            onDragEnd={({ active, over }) => {
              if (!over || active.id === over.id) return;
              setOrder(arrayMove(order, order.indexOf(active.id), order.indexOf(over.id)));
              toast.success('確認する順番を変更しました');
            }}
          >
            <SortableContext items={order} strategy={verticalListSortingStrategy}>
              <ol>
                {order.map((id) => (
                  <Step key={id} id={id} selected={id === key} title={title(id)} choose={choose} />
                ))}
              </ol>
            </SortableContext>
          </DndContext>
          <Dialog.Root open={open} onOpenChange={setOpen}>
            <div className="mt-6">
              <Dialog.Trigger asChild>
                <Button>
                  <LayoutGrid size={16} />
                  画面一覧　
                  <Count value={entries.length} />
                </Button>
              </Dialog.Trigger>
            </div>
            <Dialog.Portal>
              <Dialog.Overlay className="fixed inset-0 bg-black/70" />
              <Dialog.Content className="fixed inset-4 mx-auto max-w-2xl overflow-y-auto rounded-3xl bg-neutral-900 p-6">
                <div className="flex items-center justify-between">
                  <Dialog.Title className="text-xl font-semibold">画面一覧</Dialog.Title>
                  <Dialog.Close className="grid size-11 place-items-center" aria-label="閉じる">
                    <X />
                  </Dialog.Close>
                </div>
                <Dialog.Description className="text-sm text-neutral-300">
                  各グループの画面数と、プレビューの開始位置を選べる一覧です。
                </Dialog.Description>
                <div className="my-5 h-60">
                  <ResponsiveContainer width="100%" height="100%">
                    <BarChart data={groups} layout="vertical">
                      <XAxis type="number" allowDecimals={false} />
                      <YAxis
                        type="category"
                        dataKey="group"
                        width={145}
                        interval={0}
                        tick={{ fontSize: 11, fill: '#eee' }}
                      />
                      <Tooltip contentStyle={{ background: '#18181a' }} cursor={false} />
                      <Bar
                        dataKey="count"
                        name="画面数"
                        fill={accent}
                        isAnimationActive={false}
                        radius={4}
                      />
                    </BarChart>
                  </ResponsiveContainer>
                </div>
                {groups.map(({ group }) => (
                  <div className="my-4" key={group}>
                    <h3 className="mb-2">{group}</h3>
                    <div className="flex flex-wrap gap-2">
                      {entries
                        .filter((e) => e.group === group)
                        .map((e) => (
                          <Button
                            key={e.id}
                            onClick={() => {
                              choose(e.id);
                              setOpen(false);
                            }}
                          >
                            {e.name}
                          </Button>
                        ))}
                    </div>
                  </div>
                ))}
              </Dialog.Content>
            </Dialog.Portal>
          </Dialog.Root>
        </section>
        <iframe
          key={key}
          onLoad={loaded}
          className="h-[844px] w-[390px] max-w-full rounded-3xl border border-white/10"
          title="操作プレビュー"
          src={'/ui/index.html#' + key}
        />
        <Toaster theme="dark" position="bottom-center" />
      </div>
    </MotionConfig>
  );
}
export default { title: 'Walkshake', component: Review };
export const Home = { args: { start: 'empty' } };
export const Album = { args: { start: 'record' } };
export const Camera = { args: { start: 'looks' } };
export const Encounters = { args: { start: 'encounters' } };
